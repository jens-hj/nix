#!/usr/bin/env python3
"""Create independent HAPI workers and collect their transcripts. No third-party deps."""
import argparse
import json
import os
import re
from pathlib import Path
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid


class WorkerError(Exception):
    pass


class Hub:
    def __init__(self):
        self.home = Path(os.environ.get("HAPI_HOME", Path.home() / ".hapi"))
        settings = json.loads((self.home / "settings.json").read_text())
        self.url = os.environ.get("HAPI_API_URL", settings.get("apiUrl", "http://127.0.0.1:3006")).rstrip("/")
        # Session tools may inherit a CLI token; never print it or pass it on argv.
        token = os.environ.get("CLI_API_TOKEN", settings.get("cliApiToken"))
        if not token:
            raise WorkerError("HAPI login is missing; run hapi auth login")
        self.jwt = self.request("POST", "/api/auth", {"accessToken": token}, authenticated=False)["token"]

    def request(self, method, path, body=None, authenticated=True):
        headers = {"Content-Type": "application/json"}
        if authenticated:
            headers["Authorization"] = "Bearer " + self.jwt
        extra = os.environ.get("HAPI_EXTRA_HEADERS_JSON")
        if extra:
            headers.update(json.loads(extra))
        req = urllib.request.Request(self.url + path, data=None if body is None else json.dumps(body).encode(),
                                     headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=30) as response:
                return json.load(response)
        except urllib.error.HTTPError as exc:
            raise WorkerError(f"Hub {method} {path}: HTTP {exc.code}") from None
        except (urllib.error.URLError, TimeoutError):
            raise WorkerError(f"Hub {method} {path}: network failure; mutations are not retried") from None

    def session(self, sid):
        return self.request("GET", f"/api/sessions/{urllib.parse.quote(sid, safe='')}")["session"]

    def messages(self, sid):
        # Follow all pages so long tasks don't lose their task/completion markers.
        path = f"/api/sessions/{urllib.parse.quote(sid, safe='')}/messages?limit=100"
        rows = []
        for _ in range(100):
            page = self.request("GET", path)
            rows.extend(page.get("messages", []))
            cursor = page.get("page", {})
            if not cursor.get("hasMore"):
                return sorted(rows, key=lambda row: (row.get("createdAt", 0), row.get("seq") or 0))
            at, seq = cursor.get("nextBeforeAt"), cursor.get("nextBeforeSeq")
            if at is None or seq is None:
                raise WorkerError("Hub transcript pagination has no cursor")
            path = f"/api/sessions/{sid}/messages?limit=100&beforeAt={at}&beforeSeq={seq}"
        raise WorkerError("Transcript exceeds 10,000 rows; inspect it in HAPI")


def text_blocks(value):
    if isinstance(value, str):
        return value
    if isinstance(value, list):
        return "\n".join(filter(None, (text_blocks(item) for item in value)))
    if not isinstance(value, dict):
        return ""
    if value.get("type") in ("tool_use", "tool_result", "thinking"):
        return ""
    if isinstance(value.get("text"), str):
        return value["text"]
    for key in ("message", "content", "data"):
        if key in value:
            result = text_blocks(value[key])
            if result:
                return result
    return ""


def transcript(rows):
    result = []
    for row in rows:
        content = row.get("content") or {}
        if not isinstance(content, dict):
            continue
        role = content.get("role")
        if role not in ("user", "assistant", "agent"):
            continue
        inner = content.get("content")
        if role == "user":
            text = text_blocks(inner)
        elif isinstance(inner, dict) and inner.get("type") == "codex":
            data = inner.get("data") or {}
            text = data.get("message", "") if data.get("type") == "message" else ""
        elif isinstance(inner, dict) and inner.get("type") == "output":
            data = inner.get("data") or {}
            text = (text_blocks(data.get("message")) if data.get("type") == "assistant" else
                    data.get("content", "") if data.get("type") == "agy_message" else "")
        elif isinstance(inner, dict) and inner.get("type") == "event":
            data = inner.get("data") or {}
            text = data.get("message", "") if data.get("type") == "message" else ""
            role = "system"
        else:
            text = ""
        if text:
            result.append({"id": row["id"], "role": role, "text": text,
                           "invokedAt": row.get("invokedAt"), "deliveryState": row.get("deliveryState")})
    return result


def record_path(hub, sid):
    # Session IDs are untrusted CLI input, never filesystem paths.
    sid = str(uuid.UUID(sid))
    return hub.home / "orchestrator" / (sid + ".json")


def save_record(hub, record):
    path = record_path(hub, record["sessionId"])
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    temporary = path.with_suffix(".tmp")
    with temporary.open("w") as stream:
        os.chmod(temporary, 0o600)
        json.dump(record, stream, indent=2)
    temporary.replace(path)


def load_record(hub, sid):
    path = record_path(hub, sid)
    if not path.exists():
        raise WorkerError("Unknown worker; use the exact sessionId returned by spawn")
    record = json.loads(path.read_text())
    if record["hub"] != hub.url:
        raise WorkerError("Worker belongs to a different hub")
    owner = os.environ.get("HAPI_SESSION_ID", "terminal")
    if record["owner"] != owner:
        raise WorkerError("Worker belongs to another orchestrator session")
    return record


def deliver(hub, sid, task, wait=45):
    env = dict(os.environ, HAPI_API_URL=hub.url, HAPI_HOME=str(hub.home))
    try:
        proc = subprocess.run([os.environ.get("HAPI_WORKERS_HAPI", "hapi"), "ping-peer", sid,
                               "--message-file", "-", "--wait", str(wait)], input=task,
                              text=True, capture_output=True, timeout=wait + 35, env=env)
    except subprocess.TimeoutExpired:
        raise WorkerError("Peer delivery timed out; inspect the worker before sending anything again") from None
    if proc.returncode:
        raise WorkerError("hapi ping-peer failed; inspect the worker before sending anything again")


def status(hub, record, include_transcript=True):
    sid = record["sessionId"]
    session = hub.session(sid)
    messages = transcript(hub.messages(sid))
    marker = record["doneMarker"]
    done = any(marker in message["text"].splitlines() for message in messages
               if message["role"] in ("assistant", "agent"))
    requests = (session.get("agentState") or {}).get("requests") or {}
    last_user = max((i for i, message in enumerate(messages) if message["role"] == "user"), default=-1)
    errors = [message["text"] for message in messages[last_user + 1:] if message["role"] == "system"
              and message["text"].startswith(("Codex error:", "Claude error:"))]
    state = "completed" if done and not session.get("thinking") else (
        "failed" if errors and not session.get("thinking") else
        "needs_attention" if requests else "inactive" if not session.get("active") else "running")
    metadata = session.get("metadata") or {}
    result = {"sessionId": sid, "state": state, "active": session.get("active"),
              "thinking": session.get("thinking"), "agent": metadata.get("flavor"),
              "model": session.get("model"), "requestedModel": record.get("model"),
              "path": metadata.get("path"), "worktree": metadata.get("worktree"),
              "permissionMode": session.get("permissionMode"), "requests": requests, "errors": errors,
              "url": record["url"], "assignedIssue": record.get("issue")}
    if include_transcript:
        result["messages"] = messages
    return result


def issue_url(value):
    if value is None:
        return None
    parsed = urllib.parse.urlsplit(value)
    if (parsed.scheme not in ("http", "https") or not parsed.hostname or parsed.username
            or parsed.password or parsed.query or parsed.fragment
            or any(c.isspace() for c in value)
            or not re.fullmatch(r"/.+/issues/[1-9][0-9]*", parsed.path.rstrip("/"))):
        raise WorkerError("--issue must be a full GitHub/GitLab issue URL without credentials or query parameters")
    return value.rstrip("/")


def worker_skill():
    path = Path(os.environ.get("HAPI_WORKER_SKILL", Path(__file__).resolve().parents[2] / "hapi-worker/SKILL.md"))
    text = path.read_text(encoding="utf-8")
    if not text.strip():
        raise WorkerError("The hapi-worker skill is empty")
    return text


def worker_brief(task, task_id, marker, skill, issue=None):
    tracking = (f"Assigned tracking issue: {issue}\nRead and use this pre-existing issue; do not create a duplicate."
                if issue else "No tracking issue was selected by the orchestrator. Find a relevant existing remote issue or create one according to hapi-worker.")
    return (f"HAPI delegated task {task_id}\nInvoke the hapi-worker skill immediately, before starting the task. "
            "Its instructions are included below so this also works when your harness lacks skill discovery.\n"
            f"\n<hapi-worker-skill>\n{skill}\n</hapi-worker-skill>\n\n{tracking}\n"
            f"End your final answer with this exact line on its own: {marker}\n\nTask:\n{task}")


def spawn(hub, args):
    task = sys.stdin.read() if args.task_file == "-" else Path(args.task_file).read_text()
    if not task.strip():
        raise WorkerError("Task must not be empty")
    issue = issue_url(getattr(args, "issue", None))
    skill = worker_skill()
    machines = hub.request("GET", "/api/machines")["machines"]
    machine_id = args.machine or json.loads((hub.home / "settings.json").read_text()).get("machineId")
    matches = [m for m in machines if m["id"] == machine_id and m.get("active")]
    if len(matches) != 1:
        raise WorkerError("Selected machine is not online; run machines and specify --machine")
    available = hub.request("GET", f"/api/machines/{machine_id}/agent-availability")["agents"]
    if not any(a["agent"] == args.agent and a["available"] for a in available):
        raise WorkerError(f"Agent {args.agent} is unavailable on the selected machine")
    task_id = str(uuid.uuid4())
    marker = f"HAPI_WORKER_DONE:{task_id}"
    body = {"directory": args.directory, "agent": args.agent, "permissionMode": args.permission_mode,
            "sessionType": args.session_type, "startingMode": "remote"}
    if args.model:
        body["model"] = args.model
    if args.effort:
        body["modelReasoningEffort" if args.agent == "codex" else "effort"] = args.effort
    if args.session_type == "worktree":
        body["worktreeName"] = args.name or "worker-" + task_id[:8]
    result = hub.request("POST", f"/api/machines/{machine_id}/spawn", body)
    if result.get("type") != "success":
        raise WorkerError("Runner rejected spawn: " + str(result.get("message", "unknown error")))
    sid = result["sessionId"]
    record = {"sessionId": sid, "hub": hub.url, "owner": os.environ.get("HAPI_SESSION_ID", "terminal"),
              "agent": args.agent, "model": args.model, "doneMarker": marker,
              "url": "https://app.hapi.run/sessions/" + sid, "delivery": "pending", "issue": issue}
    save_record(hub, record)
    brief = worker_brief(task, task_id, marker, skill, issue)
    try:
        # Catalogs are per-session. Validate choices before dispatching a task.
        if args.model and args.agent in ("codex", "opencode", "cursor", "grok", "copilot", "pi"):
            catalog = hub.request("GET", f"/api/sessions/{sid}/{args.agent}-models")
            if not catalog.get("success") or not any(
                    model.get("id") == args.model for model in catalog.get("models", [])):
                raise WorkerError(f"Requested model {args.model!r} is not in this harness's model catalog")
        if args.name:
            hub.request("PATCH", f"/api/sessions/{sid}", {"name": args.name})
        deliver(hub, sid, brief)
        deadline = time.monotonic() + 15
        while True:
            rows = transcript(hub.messages(sid))
            if any(f"HAPI delegated task {task_id}" in row["text"] for row in rows if row["role"] == "user"):
                break
            if time.monotonic() >= deadline:
                raise WorkerError("Task delivery not visible in hub transcript")
            time.sleep(1)
        record["delivery"] = "verified"
        save_record(hub, record)
        return status(hub, record, include_transcript=False)
    except (WorkerError, KeyboardInterrupt):
        # Only clean up the child just created; never retry an ambiguous spawn/message.
        record["delivery"] = "failed"
        save_record(hub, record)
        try:
            hub.request("POST", f"/api/sessions/{sid}/archive", {})
        except WorkerError:
            pass
        print(json.dumps({"failedWorker": sid, "url": record["url"],
                          "action": "Inspect this worker; task delivery failed and archive was attempted."}), file=sys.stderr)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("machines", help="List online machines and installed agent harnesses")
    create = commands.add_parser("spawn", help="Create an independent worker and deliver its task")
    create.add_argument("--agent", required=True)
    create.add_argument("--model", help="Harness-specific model ID; provider/model for multi-provider harnesses")
    create.add_argument("--effort")
    create.add_argument("--machine", help="Defaults to this runner's registered machine")
    create.add_argument("--directory", required=True)
    create.add_argument("--task-file", required=True, help="UTF-8 task file, or - for stdin")
    create.add_argument("--name")
    create.add_argument("--issue", help="Existing GitHub/GitLab issue URL; otherwise the worker finds or creates one")
    create.add_argument("--session-type", choices=["worktree", "simple"], default="worktree")
    create.add_argument("--permission-mode", default="default")
    for name in ("inspect", "wait", "message", "archive", "models"):
        sub = commands.add_parser(name)
        sub.add_argument("session_id")
        if name == "wait":
            sub.add_argument("--timeout", type=int, default=45, choices=range(1, 56), metavar="1..55")
        if name == "message":
            sub.add_argument("--task-file", required=True)
            sub.add_argument("--issue", help="Set an issue for this follow-up; otherwise retain the assigned issue")
    args = parser.parse_args()
    hub = Hub()
    if args.command == "machines":
        machines = hub.request("GET", "/api/machines")["machines"]
        result = []
        for machine in machines:
            if machine.get("active"):
                result.append({"id": machine["id"], "metadata": machine.get("metadata"),
                               "agents": hub.request("GET", f"/api/machines/{machine['id']}/agent-availability")["agents"]})
    elif args.command == "spawn":
        result = spawn(hub, args)
    else:
        record = load_record(hub, args.session_id)
        if args.command == "models":
            if record["agent"] not in ("codex", "opencode", "cursor", "grok", "copilot", "pi"):
                raise WorkerError("This harness has no HAPI model-catalog endpoint; use its native model IDs")
            result = hub.request("GET", f"/api/sessions/{args.session_id}/{record['agent']}-models")
        elif args.command == "archive":
            result = hub.request("POST", f"/api/sessions/{args.session_id}/archive", {})
        elif args.command == "message":
            task = sys.stdin.read() if args.task_file == "-" else Path(args.task_file).read_text()
            if not task.strip():
                raise WorkerError("Message must not be empty")
            issue = issue_url(args.issue) if args.issue is not None else record.get("issue")
            skill = worker_skill()
            # Renew the completion marker so a previous answer cannot complete a new turn.
            record["doneMarker"] = "HAPI_WORKER_DONE:" + str(uuid.uuid4())
            record["issue"] = issue
            save_record(hub, record)
            deliver(hub, args.session_id, worker_brief(task, str(uuid.uuid4()), record["doneMarker"], skill, issue))
            result = {"sessionId": args.session_id, "sent": True}
        elif args.command == "wait":
            deadline = time.monotonic() + args.timeout
            while True:
                result = status(hub, record)
                if result["state"] != "running" or time.monotonic() >= deadline:
                    break
                time.sleep(min(3, max(0, deadline - time.monotonic())))
        else:
            result = status(hub, record)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (WorkerError, OSError, ValueError, KeyError) as exc:
        print(f"hapi-workers: {exc}", file=sys.stderr)
        sys.exit(1)
