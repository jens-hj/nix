"""Regression checks for worker lifecycle and transcript interpretation."""
import importlib.util
import json
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import uuid
from types import SimpleNamespace

spec = importlib.util.spec_from_file_location("workers", Path(__file__).with_name("hapi-workers.py"))
w = importlib.util.module_from_spec(spec)
spec.loader.exec_module(w)


def row(role, inner):
    return {"id": str(uuid.uuid4()), "content": {"role": role, "content": inner}}


class StatusHub:
    def __init__(self, rows, thinking=False, requests=None):
        self.rows = rows
        self.thinking = thinking
        self.requests = requests or {}

    def session(self, sid):
        return {"active": True, "thinking": self.thinking, "agentState": {"requests": self.requests}}

    def messages(self, sid):
        return self.rows


class WorkerTests(unittest.TestCase):
    def setUp(self):
        self.marker = "HAPI_WORKER_DONE:" + str(uuid.uuid4())
        self.record = {"sessionId": str(uuid.uuid4()), "doneMarker": self.marker, "url": "worker"}

    def state(self, rows, **kwargs):
        return w.status(StatusHub(rows, **kwargs), self.record)["state"]

    def test_user_echo_cannot_complete_worker(self):
        self.assertEqual(self.state([row("user", {"text": self.marker})]), "running")

    def test_tool_and_reasoning_markers_cannot_complete_worker(self):
        rows = [row("agent", {"type": "codex", "data": {"type": "tool-call", "message": self.marker}}),
                row("agent", {"type": "codex", "data": {"type": "reasoning", "text": self.marker}}),
                row("agent", {"type": "output", "data": {"type": "assistant", "message": {
                    "content": [{"type": "tool_use", "text": self.marker}]}}})]
        self.assertEqual(self.state(rows), "running")

    def test_claude_and_codex_completion(self):
        claude = row("agent", {"type": "output", "data": {"type": "assistant", "message": {
            "content": [{"type": "text", "text": "Result\n" + self.marker}]}}})
        codex = row("agent", {"type": "codex", "data": {"type": "message", "message": "Result\n" + self.marker}})
        for message in (claude, codex):
            self.assertEqual(self.state([message]), "completed")
            self.assertEqual(self.state([message], thinking=True), "running")

    def test_old_marker_and_idle_do_not_complete_new_task(self):
        old = row("agent", {"type": "codex", "data": {"type": "message", "message": "HAPI_WORKER_DONE:old"}})
        self.assertEqual(self.state([old]), "running")

    def test_attention_and_runtime_error_are_not_success(self):
        self.assertEqual(self.state([], requests={"approval": {"tool": "Bash"}}), "needs_attention")
        error = row("agent", {"type": "event", "data": {"type": "message", "message": "Codex error: bad model"}})
        self.assertEqual(self.state([error]), "failed")

    def test_large_answer_is_not_truncated(self):
        text = "x" * 12000 + "\n" + self.marker
        message = row("agent", {"type": "codex", "data": {"type": "message", "message": text}})
        self.assertEqual(w.transcript([message])[0]["text"], text)

    def test_worker_ownership_and_path_validation(self):
        with tempfile.TemporaryDirectory() as temp:
            hub = type("Hub", (), {"home": Path(temp), "url": "http://local"})()
            record = dict(self.record, hub=hub.url, owner="parent-one")
            w.save_record(hub, record)
            with patch.dict(w.os.environ, {"HAPI_SESSION_ID": "parent-one"}):
                self.assertEqual(w.load_record(hub, record["sessionId"]), record)
            with patch.dict(w.os.environ, {"HAPI_SESSION_ID": "parent-two"}):
                with self.assertRaises(w.WorkerError):
                    w.load_record(hub, record["sessionId"])
            with self.assertRaises(ValueError):
                w.record_path(hub, "../../settings")

    def test_transcript_pagination_collects_older_task(self):
        hub = object.__new__(w.Hub)
        pages = [
            {"messages": [{"id": "new", "createdAt": 2, "seq": 2}],
             "page": {"hasMore": True, "nextBeforeAt": 2, "nextBeforeSeq": 2}},
            {"messages": [{"id": "old", "createdAt": 1, "seq": 1}], "page": {"hasMore": False}},
        ]
        with patch.object(hub, "request", side_effect=pages) as request:
            self.assertEqual([r["id"] for r in hub.messages(self.record["sessionId"])], ["old", "new"])
            self.assertIn("beforeAt=2&beforeSeq=2", request.call_args.args[1])

    def test_empty_task_creates_no_session(self):
        with tempfile.NamedTemporaryFile(mode="w") as task:
            task.write("   "); task.flush()
            hub = unittest.mock.Mock()
            with self.assertRaises(w.WorkerError):
                w.spawn(hub, SimpleNamespace(task_file=task.name))
            hub.request.assert_not_called()

    def test_delivery_failure_archives_only_new_child_without_retry(self):
        with tempfile.TemporaryDirectory() as temp:
            home = Path(temp)
            (home / "settings.json").write_text(json.dumps({"machineId": "machine"}))
            (home / "task.txt").write_text("Do the scoped task")
            hub = unittest.mock.Mock(home=home, url="http://local")
            hub.request.side_effect = [
                {"machines": [{"id": "machine", "active": True}]},
                {"agents": [{"agent": "claude", "available": True}]},
                {"type": "success", "sessionId": self.record["sessionId"]},
                {"ok": True},
            ]
            args = SimpleNamespace(task_file=str(home / "task.txt"), machine=None, agent="claude",
                                   directory=temp, permission_mode="default", session_type="simple",
                                   model=None, effort=None, name=None)
            with patch.object(w, "deliver", side_effect=w.WorkerError("ambiguous delivery")) as deliver:
                with patch("sys.stderr"), self.assertRaises(w.WorkerError):
                    w.spawn(hub, args)
                deliver.assert_called_once()
            self.assertEqual(hub.request.call_args.args,
                             ("POST", f"/api/sessions/{self.record['sessionId']}/archive", {}))
            self.assertEqual(json.loads(w.record_path(hub, self.record["sessionId"]).read_text())["delivery"], "failed")

    def test_issue_urls_are_unambiguous_and_support_self_hosted_gitlab(self):
        for url in ("https://github.com/owner/repo/issues/12",
                    "https://gitlab.example.org/group/subgroup/project/-/issues/34/"):
            self.assertEqual(w.issue_url(url), url.rstrip("/"))
        for url in ("#12", "12", "https://github.com/owner/repo/pull/12",
                    "https://token@github.com/owner/repo/issues/12",
                    "https://github.com/owner/repo/issues/12?token=secret"):
            with self.assertRaises(w.WorkerError):
                w.issue_url(url)

    def test_worker_skill_and_issue_arrive_in_first_message_and_record(self):
        for issue in (None, "https://github.com/owner/repo/issues/12"):
            with self.subTest(issue=issue), tempfile.TemporaryDirectory() as temp:
                home = Path(temp)
                (home / "settings.json").write_text(json.dumps({"machineId": "machine"}))
                (home / "task.txt").write_text("Implement the assigned slice")
                hub = unittest.mock.Mock(home=home, url="http://local")
                hub.request.side_effect = [
                    {"machines": [{"id": "machine", "active": True}]},
                    {"agents": [{"agent": "claude", "available": True}]},
                    {"type": "success", "sessionId": self.record["sessionId"]},
                ]
                args = SimpleNamespace(task_file=str(home / "task.txt"), machine=None, agent="claude",
                                       directory=temp, permission_mode="default", session_type="simple",
                                       model=None, effort=None, name=None, issue=issue)
                sent = []
                def send(h, sid, brief):
                    sent.append(brief)
                    hub.messages.return_value = [row("user", {"text": brief})]
                with patch.object(w, "deliver", side_effect=send), patch.object(w, "status", return_value={}):
                    w.spawn(hub, args)
                self.assertIn(w.worker_skill(), sent[0])
                self.assertIn("Implement the assigned slice", sent[0])
                if issue:
                    self.assertIn("Assigned tracking issue: " + issue, sent[0])
                else:
                    self.assertIn("No tracking issue was selected", sent[0])
                record = json.loads(w.record_path(hub, self.record["sessionId"]).read_text())
                self.assertEqual(record["issue"], issue)
                self.assertEqual(record["delivery"], "verified")

    def test_missing_worker_skill_fails_before_creating_a_session(self):
        with tempfile.NamedTemporaryFile(mode="w") as task:
            task.write("A valid task"); task.flush()
            hub = unittest.mock.Mock()
            with patch.dict(w.os.environ, {"HAPI_WORKER_SKILL": "/does/not/exist"}):
                with self.assertRaises(FileNotFoundError):
                    w.spawn(hub, SimpleNamespace(task_file=task.name, issue=None))
            hub.request.assert_not_called()

    def test_followup_reinvokes_skill_and_retains_or_updates_issue(self):
        old_issue = "https://github.com/owner/repo/issues/12"
        for override in (None, "https://gitlab.example.org/team/project/-/issues/34"):
            with self.subTest(override=override), tempfile.TemporaryDirectory() as temp:
                hub = SimpleNamespace(home=Path(temp), url="http://local")
                record = dict(self.record, hub=hub.url, owner="terminal", issue=old_issue)
                w.save_record(hub, record)
                args = ["hapi-workers", "message", record["sessionId"], "--task-file", "-"]
                if override:
                    args += ["--issue", override]
                with patch.dict(w.os.environ, {"HAPI_SESSION_ID": "terminal"}), \
                     patch.object(w, "Hub", return_value=hub), patch.object(w, "deliver") as send, \
                     patch("sys.argv", args), patch("sys.stdin", io.StringIO("Continue the task")), \
                     patch("sys.stdout", io.StringIO()):
                    w.main()
                updated = json.loads(w.record_path(hub, record["sessionId"]).read_text())
                self.assertEqual(updated["issue"], override or old_issue)
                self.assertNotEqual(updated["doneMarker"], record["doneMarker"])
                self.assertIn(w.worker_skill(), send.call_args.args[2])
                self.assertIn("Assigned tracking issue: " + (override or old_issue), send.call_args.args[2])


if __name__ == "__main__":
    unittest.main()
