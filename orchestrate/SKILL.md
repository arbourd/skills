---
name: orchestrate
description: Spin up and manage Codex, Claude, or another interactive agent in Rex. Use for standalone launches, task delegation, and follow-up.
---

Read the `$rex` skill and load the guide from the installed Rex CLI. If the user names a remote host, put `-S HOST` before each Rex command.
Pass the full session ID with `-s` and the full pane ID with `-b` wherever the command takes a pane.

## Choose the workflow

- Standalone launch: select the Rex target, then launch and report the pane.
- New delegation: select the Rex target, prepare delegation, launch workers, assign tasks, and monitor results.
- Follow-up or resume: [reuse the existing delegation](#follow-up-or-resume).

## Select the Rex target

Use the host and layout the user requests.

In a Codex background session, `REX_BLOCK` and `rex whoami` can identify another pane. List sessions with `rex ls --json`. Inspect the matching session with `rex session inspect "$session_id" --json`. If the request refers to that session's focused pane, use the active window's `focused_block_id`. If several targets fit, ask the user.

## Prepare delegation

Choose an unused folder name that describes the work, such as `auth-refactor/` or `pr-412-review/`. In a Git worktree, read `$git-tmp`. Create the run directory with `git tmp path <folder>/`. If path resolution fails, follow the error guidance in `$git-tmp`.

Outside a Git worktree, use `mktemp -d "${TMPDIR:-/tmp}/orchestrate.XXXXXX"`. Use a location that both the controller and the workers can access. For a remote host, confirm that the project and handoff paths are accessible before launching.

In `run.md`, record the project path, Rex host and session ID, and each task's ID, dependencies, and absolute result path. Pin the work folder before handing off any paths from `git tmp`.

## Launch

Use the requested agent CLI and project directory. If the layout is unspecified, open a tab. Name it after the CLI for a standalone launch or after the task for delegation.

```sh
rex window new -s "$session_id" "$tab_name" -c "$project_dir" --focus=false --json -- "$agent_cli"
rex split -s "$session_id" -b "$anchor_pane" --split="$direction" -c "$project_dir" --focus=false --json -- "$agent_cli"
```

Use the command for the requested layout. If the user asks to focus the new pane, use `--focus=true`. For a floating pane, inspect `session.new_layer` on the connected server and follow the Rex guide. If the server lacks that method, ask whether a tab works.

For tabs and splits, save the new pane ID from `.block_ids[0]`. If launch times out, inspect the session before retrying. For a standalone launch, report the session and pane once the agent opens and finish. For delegation, record each worker pane ID in `run.md` before assigning tasks.

## Assign tasks

Wait for the agent's input prompt. If startup pauses for sign-in, trust, or approval, report the prompt. Send the task ID, scope, expected outcome, and any file ownership limits. Include the absolute paths to input notes and the assigned result, plus the [worker handoff](#worker-handoff) instructions.

Save the assignment text to `<task-id>.assignment.md` in the run directory. Set `assignment_file` to that path.

```sh
rex send -s "$session_id" -b "$worker_pane" < "$assignment_file" &&
  rex send-key -s "$session_id" -b "$worker_pane" enter
rex capture -s "$session_id" -b "$worker_pane" --trim --unwrap | tail -n 60
```

Look for the submitted message or signs that the agent started work. If the complete assignment remains in the input box, press Enter again and capture the pane. If submission is uncertain, inspect the pane before sending any more input. Record submission status in the run log.

Assign each independent task before waiting for its result. Assign dependent tasks once their required outputs exist.

## Monitor results

Poll outstanding result paths together and record each task's outcome in `run.md`. If a worker stalls, capture its pane. If a worker exits without a result, record and report the missing handoff. When a dependency completes, assign any tasks that are ready. If a dependency fails or has a missing handoff, record the tasks it blocks. Continue until each task has a result, is blocked, or has a recorded missing handoff.

## Follow-up or resume

Read the existing `run.md` and results to recover the project, host, session, worker panes, and task status. If the stored host is remote, use its `-S HOST` for each Rex command. Inspect the worker panes to establish their current state.

For a follow-up, reuse the worker pane. Record a fresh task ID, dependencies, and absolute result path in the existing run log. Go to Assign tasks, then Monitor results.

On resume, retain existing task IDs and result paths. Inspect the pane before retrying an uncertain submission. Assign tasks that are ready and remain unsubmitted, then continue at Monitor results.

## Finish

Report task outcomes, blockers, and the run directory. Leave worker panes open. Keep the run files if interrupted. Once the user authorizes cleanup, account for all handoffs and remove only this run's directory. For a directory from `git tmp`, follow the unpin and removal rules in `$git-tmp`.

## Worker handoff

When the task finishes or is blocked, write `<task-id>.draft.md` beside the assigned result path. Include the status, outcome, changed paths, verification results, and any blocker. Rename the draft to the assigned `<task-id>.result.md` path. Wait for follow-up.
