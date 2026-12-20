# AGENTS.md

Each skill has its own top-level directory with a `SKILL.md` file.

## Commits

Start each commit subject with the skill name, such as `orchestrate: Add a Codex example`. Use `ci:` for changes under `.github/` and `tests:` for test-only changes. Release notes use commit subjects as written.

## Change skills

- Name each skill directory after the skill. Put its scripts in `scripts/` within that directory.
- Skills run from their installed locations. Locate the target repository using the current working directory.

## Test locally

- Use a `gh` stub for every run of the release script's `create` command.
- Use `release-fixture` in [tests/release_test.nu](tests/release_test.nu). It creates a local Git remote and substitutes a stub for `gh`.
- Define Nushell tests with `@test` commands in `tests/*_test.nu`. Limit test names to letters, digits, spaces, and `, . : / - _`. The runner invokes each test by its bare name.
- Keep test files in the scratch `home` that `@before-each` passes as `$in`. Tests run in parallel in separate `nu -n` processes. If a test fails, `@after-each` still removes the scratch home.

## Update documentation

If you add, remove, or rename a skill, or change its requirements, update the skill table in [README.md](README.md).

## GitHub Release

Follow [github-release/SKILL.md](github-release/SKILL.md) from the repository root. Use the script in this checkout at `github-release/scripts/release.nu`. Agents must never push tags or publish releases.

Include commits that change a skill in ways its users notice. Skip commits that change only `.github/`, `tests/`, or repository documentation.

## Validate changes

For script changes, run the test suite before reporting completion. It requires `nu` and `git`.

```sh
tests/run
```

Report failures or skipped checks.

- For workflow changes, run `actionlint`. Keep each `# renovate:` comment directly above its `version:` line.
- For changes to `.github/renovate.json`, run `bunx --package renovate renovate-config-validator --strict`.
