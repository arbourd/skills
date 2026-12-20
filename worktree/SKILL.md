---
name: worktree
description: Create a new worktree, open an existing branch or PR in a worktree, list, merge, or remove Git worktrees with worktrunk (`wt`). Open each worktree in its own Rex session.
---

Read the `$rex` skill for terminal operations. Read `--help` before first use of a `wt` or `rex` command or flag in the session.

If `wt` asks for approval to run project hooks, show the commands to the user. Pass `-y` only after the user approves them.

## Find a session

Use the exact Rex session label `<repo>.<branch>`, with the branch sanitized as in the switch command below. The `sanitize` filter replaces `/` with `-`. Use `rex ls --json` to find the label and get its `session_id`. If several sessions match, ask the user to choose.

## Create or open

1. Find the session. If it exists, reuse it and get the worktree path from `wt list --format json`. Go directly to step 5.
2. Choose the shell. Use the Rex app's startup command from `defaults read com.superlogical.rex Workspace.terminalStartupCommand`. If that command fails or prints nothing, use `$SHELL`. If the user names an agent CLI, replace `<shell>` with that CLI. If the user gives the agent a task, pass it as one quoted argument after the CLI name.
3. Run the command below. Drop `-c` for an existing branch or PR. Add `-b <base>` if the user names a base. Use `pr:<number>` for a GitHub PR.

   ```sh
   wt switch -c <branch> --no-cd --format json -x rex -- new '{{ repo }}.{{ branch | sanitize }}' -- <shell>
   ```

   Rex starts in the worktree even with `--no-cd`.

4. Read the switch result from stdout even if the command fails. If it fails, report the error and any worktree it created, then stop. On success, find the new session.
5. Report the branch, worktree path, and Rex session ID.

## List

Run `wt list`. Use `wt list --format json` when you need branch and path fields.

## Merge or remove

1. Resolve the worktree path and branch with `wt list --format json`. Find its Rex session.
2. If a session exists, list its panes with `rex block ls -s "$session_id" --json`. Inspect each terminal with `rex block call -s "$session_id" -b "$block_id" process`. If a pane runs anything other than an idle shell, or its state is unclear, ask before proceeding.
3. Make sure that the user authorizes any branch deletion, commit, or rebase that Worktrunk will perform. Use `--no-delete-branch` for removal when the user asks to keep the branch.
4. If a session exists, close it with `rex kill "$session_id"` before proceeding.
5. To remove the worktree, run `wt remove --foreground "$path"`. To merge it, run `wt -C "$path" merge <target>`. Omit `<target>` to merge into the default branch.
6. If Worktrunk refuses the operation, report the reason. Use `--force` only with explicit approval to discard worktree changes. Use `--force-delete` only with explicit approval to delete an unmerged branch.
7. Use `wt list` and `rex ls` to make sure that the worktree and session are gone. Report the outcome, including whether the branch remains.
