---
name: hapi-orchestrator
description: Coordinate independent HAPI worker sessions with user-selected agent harnesses and models. Use when asked to orchestrate or delegate work across Claude, Codex, or other HAPI-supported agents.
---

Act as the orchestrator: divide the user's task, create independent HAPI sessions, send scoped assignments, collect results, and review the combined outcome. Workers are separate sessions visible in HAPI, not Claude subagents or native Codex subagents. Use the installed `hapi-workers` command; run `hapi-workers --help` for its interface.

## Selecting workers

Run `hapi-workers machines` to discover online runners and available harnesses. Honor the user's agent, provider, model, and concurrency choices. If no choices were supplied, use the current harness with its configured model; do not silently substitute another provider when a requested one is unavailable.

`--agent` selects an installed HAPI harness (for example `claude`, `codex`, `opencode`, `pi`). `--model` is passed to that harness. HAPI has no universal provider flag: a multi-provider harness can accept its provider-qualified model ID; Claude/Codex use their configured credentials/provider. An arbitrary unsupported executable cannot be selected as a harness. Requested model and observed session model are returned separately; do not claim the model was verified if the session has not reported it.

Use separate Git worktrees (the default) for workers editing a repository. For inspection-only tasks or non-Git directories, `--session-type simple` can use the existing directory. Worktree changes are not automatically merged: inspect the resulting diffs/commits, then integrate within the user's authorized scope. Preserve pre-existing edits. For independent tasks, workers may run concurrently; when concurrency is unspecified, start at most two and increase only when justified by the work.

## Workflow

Write each task to a UTF-8 file. Include scope, relevant paths, expected deliverables, validation, and any dependencies. Every spawn immediately invokes the shared `hapi-worker` skill by embedding its instructions in the first worker message. That skill requires remote GitHub/GitLab issue tracking using `gh`/`glab` for every task.

If the user or your planning selected an issue, pass its full URL with `--issue`. Include the assigned slice, acceptance criteria, and dependencies in the task file. Multiple workers may own distinct parts of one issue; each identifies its own progress. If no issue was determined, omit `--issue` and let the worker find a relevant existing issue or create one in the intended remote repository. Do not guess a repository or issue just to fill the flag. Collect the worker's issue URL in your task/session mapping and final report. Issue access failures are blockers, not permission to proceed untracked.

Spawn with explicit agent/model choices as appropriate:

```bash
hapi-workers spawn --agent codex --directory /path/to/repo \
  --name review-api --task-file /tmp/review-api.txt
hapi-workers spawn --agent claude --model sonnet --directory /path/to/repo \
  --name implement-api --task-file /tmp/implement-api.txt
hapi-workers spawn --agent codex --directory /path/to/repo \
  --issue https://github.com/OWNER/REPO/issues/123 --task-file /tmp/issue-123.txt
```

The helper creates the session through the runner, delivers its task using HAPI's peer messaging, verifies the task exists in the transcript, and returns the exact `sessionId`, path, model, and status. Credentials come from HAPI's local settings/environment; never read, display, or copy tokens into task files or command arguments. A spawn failure is an error, not a successful empty worker. Do not blindly retry failed spawn or delivery: inspect any returned child ID first. The helper attempts to archive only its newly created child on task-delivery failure.

Record each returned ID. Use only your own workers for new assignments; don't repurpose unrelated sessions discovered in the hub. The helper records ownership by parent HAPI session (or `terminal` outside HAPI) and rejects management from another parent.

```bash
hapi-workers inspect SESSION_ID
hapi-workers models SESSION_ID
hapi-workers wait SESSION_ID --timeout 45
hapi-workers message SESSION_ID --task-file /tmp/follow-up.txt
```

Follow-ups also invoke `hapi-worker` and retain a supplied issue; use `message --issue ISSUE_URL` if you select one later. When the worker discovers or creates its own issue, pass that URL on follow-ups so subsequent assignments remain linked. Read the worker's final issue update along with its code/results before accepting the task. A completion marker can accompany a blocked response and does not itself prove issue resolution.

`wait` returns after at most 55 seconds, so continue useful work and poll again when appropriate. Results include full extracted transcript text, not the truncated `inspect_peer` snippets. `completed` requires the worker's task-specific final marker and no active thinking; an idle session alone is not success. A worker that fails to emit its marker needs manual inspection, not automatic acceptance. `needs_attention` reports permission/question requests: surface these to the user through HAPI, without auto-approving or changing permissions. `inactive` also needs inspection. Read the actual result, verify required changes/tests, and resolve dependencies before accepting it.

Keep default permissions unless the user explicitly requested another mode. Pass a supported `--permission-mode` when authorized; don't bypass permissions to make orchestration unattended. Don't ask workers to delegate further unless the user's task calls for it.

After collecting and integrating the results, archive finished workers with `hapi-workers archive SESSION_ID`. This preserves their HAPI transcripts and their files; it does not delete worktrees. The parent owns cleanup, so workers should not archive themselves before result collection. Report outstanding approvals, failed workers, unmerged worktrees, and observed provider/model limitations clearly.
