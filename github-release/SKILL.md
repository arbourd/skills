---
name: github-release
description: Plan a repository release, prepare its notes, and create a draft GitHub release.
argument-hint: "[major|minor|patch]"
disable-model-invocation: true
---

# GitHub Release

Invoke as `$github-release [major|minor|patch]` from the target repository.

Requires Git, `nu`, authenticated `gh`, and a github.com remote named `origin`.
Existing release tags must use the `vX.Y.Z` format.

Use the agent's built-in question tool, such as `AskUserQuestion`, `request_user_input`, or `request_user_input_async`, for user decisions. If no question tool is available, ask in chat. Wait for the user's answer.

## 1. Plan

If the repository's `AGENTS.md` has a `## GitHub Release` section, read it.
Use its commit selection, version bump, and release body rules in place of the corresponding defaults below.
Repository bump rules select one of `major`, `minor`, or `patch`.
If the section is absent, use the defaults.

Use the supplied bump, or use `patch` for the preview.
If the argument is invalid, ask the user to correct it.
Run both script commands with the target repository as the working directory.

```bash
nu <skill-dir>/scripts/release.nu plan <major|minor|patch>
```

The plan contains `repo`, `current`, `base_sha`, `next`, `sha`, and first-parent commits with their changed files.
Both commands require a clean checkout of the GitHub default branch in sync with `origin`.
The plan sets `current` to the release that GitHub marks Latest.
This release must be the highest published version.
The plan records its commit hash in `base_sha`.
If GitHub has no release, `current` is the highest `vX.Y.Z` tag on `origin`.
If neither exists, `current` and `base_sha` are null, the base version is `v0.0.0`, and the plan covers all history.

## 2. Review and choose a version

Review every planned commit and read each linked PR with `gh pr view N --repo <repo>`.
Identify which changes affect users and which break compatibility.

If `AGENTS.md` lacks a `## GitHub Release` section, propose one based on the reviewed changes.
Include a concrete commit selection rule and any repository-specific bump or release body rules identified during the review.

If the user supplied a bump, use it and flag any mismatch with the changes.
If the user omitted the bump, recommend one in a sentence and use the question tool to offer Patch, Minor, and Major.
Put the recommended option first. Show each option's version and a brief description.
Wait for the user's choice before writing the notes.

Default bump rules:

- Major for breaking changes.
- Minor for new features.
- Patch for fixes.

Use the chosen version for the rest of the workflow.
If the chosen bump differs from the preview, calculate the version from `current` (or `v0.0.0` if `current` is null).
Retain the reviewed plan's `sha`, `current`, and `base_sha`.

## 3. Write release notes

By default, include every change that downstream users notice.
Skip changes with no downstream effect, such as test-only edits, internal refactors, and routine CI or Renovate maintenance.

Use the following format if the repository does not specify its own release body format.

```markdown
## Changelog

- abc1234 <commit subject as written>

**Full Changelog**: https://github.com/<repo>/compare/<current>...<next>
```

For this format, use one bullet per included commit with its short SHA and original subject.
Include each reference once.
Substitute the plan's `repo`, `current`, and the chosen version for `next`.
If `current` is null, use `https://github.com/<repo>/commits/<next>` as the full changelog link.

Account for every reviewed commit in the notes or as an excluded change under the commit selection rules.

## 4. Create the draft

Show the chosen version and the complete release body.
Use the question tool to request approval to create the draft.
If the user requests edits, revise the notes and present them again for approval.
Wait for explicit approval of the final version and body.
After approval, save the body in a temporary directory created with `mktemp -d "${TMPDIR:-/tmp}/release-notes.XXXXXX"`.

```bash
nu <skill-dir>/scripts/release.nu create <vX.Y.Z> <notes-file> <sha> <current> <base-sha>
```

Pass the reviewed plan's `sha`, `current`, and `base_sha`.
For each null value, pass the literal string `none`.
The script requires a clean checkout of the current GitHub default branch at that commit, in sync with `origin`.
If the reviewed commit, release base tag, or base commit changes, repeat the plan, review, and approval steps before creating the draft.

## 5. Report

Report the version change, notes entry count, reviewed commit count, and draft URL after successful creation.
Leave tagging and publishing to the user in GitHub.
Ask before deleting the notes directory.
