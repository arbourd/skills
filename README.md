# skills

Agent skills for Claude Code, Codex, and other agents that support `SKILL.md`.

## Installation

Copy the skill directory into your agent's skills directory. For example, install `worktree` for Claude Code from this repository with the following command.

```sh
cp -R worktree ~/.claude/skills/
```

## Skills

Read each skill for its instructions and requirements.

| Skill | Description | Requires |
| --- | --- | --- |
| [github-release](github-release/SKILL.md) | Plan a repository release, prepare its notes, and create a draft GitHub release. | Git, Nushell (`nu`), GitHub CLI (`gh`), github.com origin |
| [orchestrate](orchestrate/SKILL.md) | Spin up and manage Codex, Claude, or another interactive agent in Rex. Use for standalone launches, task delegation, and follow-up. | Rex, `rex` skill, `git-tmp` in Git worktrees |
| [tabulate](tabulate/SKILL.md) | Tabulate findings with stable IDs. Use for a requested findings table or to consolidate findings from multiple sources. | |
| [worktree](worktree/SKILL.md) | Create a new worktree, open an existing branch or PR in a worktree, list, merge, or remove Git worktrees with worktrunk (`wt`). Open each worktree in its own Rex session. | Git, worktrunk (`wt`), Rex, `rex` skill |
