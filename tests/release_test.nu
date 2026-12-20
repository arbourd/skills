use std/assert
use std/testing *

const SCRIPT = (path self | path dirname | path dirname | path join github-release scripts release.nu)

@before-each
def setup [] {
    {home: (mktemp -d -t release-test.XXXXXX)}
}

@after-each
def teardown [] {
    rm -rf $in.home
}

def release-fixture [home: string, --first-release, --sha256] {
    let repo = $home | path join repo
    let origin = $home | path join origin.git
    let gh = $home | path join gh
    let notes = $home | path join notes.md

    let format = if $sha256 { "sha256" } else { "sha1" }
    mkdir $repo
    ^git init -q --bare $"--object-format=($format)" $origin
    do {
        cd $repo
        ^git init -q -b main $"--object-format=($format)"
        ^git config user.name Human
        ^git config user.email h@example.com
        ^git config commit.gpgsign false
        ^git config core.hooksPath /dev/null
        ^git config $"url.($origin).insteadOf" git@github.com:arbourd/skills.git
        ^git remote add origin git@github.com:arbourd/skills.git
        "a" | save LICENSE
        ^git add LICENSE
        ^git commit -qm "Previous release"
        if not $first_release { ^git tag v0.1.10 }
        ^git -c user.name="renovate[bot]" commit --allow-empty -qm "Update dependency (#7)"
        mkdir worktree tabulate
        "a" | save worktree/SKILL.md
        "b" | save tabulate/SKILL.md
        "c" | save README.md
        ^git add .
        ^git commit -qm "Add skills"
        ^git push -q origin main --tags
    }

    r##'#!/bin/sh
for last do :; done
[ "$last" = arbourd/skills ] || exit 1
case "$1 $2" in
    "release view")
        [ "$*" = "release view --json tagName --jq .tagName --repo arbourd/skills" ] || exit 2
        [ ! -f "$RELEASE_FIXTURE/error" ] || { cat "$RELEASE_FIXTURE/error" >&2; exit 1; }
        [ -s "$RELEASE_FIXTURE/latest" ] || { echo "release not found" >&2; exit 1; }
        cat "$RELEASE_FIXTURE/latest" ;;
    "repo view")
        [ "$*" = "repo view --json defaultBranchRef --jq .defaultBranchRef.name arbourd/skills" ] || exit 2
        cat "$RELEASE_FIXTURE/default-branch" ;;
    "release list")
        [ "$*" = "release list --limit 1000 --json tagName --jq .[].tagName --repo arbourd/skills" ] || exit 2
        cat "$RELEASE_FIXTURE/drafts" ;;
    "release create")
        printf '%s\n' "$@" > "$RELEASE_FIXTURE/gh-args"
        echo https://example.test/release ;;
    *) exit 1 ;;
esac
'## | save $gh
    ^chmod +x $gh
    (if $first_release { "" } else { "v0.1.10\n" }) | save ($home | path join latest)
    "main\n" | save ($home | path join default-branch)
    "" | save ($home | path join drafts)
    "## Fixed\n- Startup\n" | save $notes
    let head = ^git -C $repo rev-parse HEAD | str trim
    let base = ^git -C $repo rev-list --max-parents=0 HEAD | str trim
    {base: $base, home: $home, repo: $repo, origin: $origin, gh: $gh, notes: $notes, head: $head}
}

def release [fixture: record, ...args: string] {
    with-env {RELEASE_FIXTURE: $fixture.home, RELEASE_GH: $fixture.gh} {
        do { cd $fixture.repo; ^nu -n $SCRIPT ...$args } | complete
    }
}

def assert-create-refused [fixture: record, version: string, sha: string, message: string, --current: string = v0.1.10] {
    let result = release $fixture create $version $fixture.notes $sha $current $fixture.base
    assert equal $result.exit_code 1
    assert str contains $result.stderr $message
    assert not ($fixture.home | path join gh-args | path exists)
}

@test
def "release plan gives the next version and commits since the latest release" [] {
    let fixture = release-fixture $in.home
    let result = release $fixture plan minor
    assert equal $result.exit_code 0 $result.stderr
    let plan = $result.stdout | from json
    assert equal [$plan.repo $plan.current $plan.next $plan.sha] [arbourd/skills v0.1.10 v0.2.0 $fixture.head]
    assert equal ($plan.commits | select author subject pr files) [
        {author: Human, subject: "Add skills", pr: null, files: [README.md tabulate/SKILL.md worktree/SKILL.md]}
        {author: "renovate[bot]", subject: "Update dependency (#7)", pr: 7, files: []}
    ]

    assert equal ((release $fixture plan major).stdout | from json | get next) v1.0.0
    assert equal ((release $fixture plan patch).stdout | from json | get next) v0.1.11
}

@test
def "release plan starts the first release from v0.0.0 and includes all history" [] {
    let fixture = release-fixture $in.home --first-release

    let result = release $fixture plan minor
    assert equal $result.exit_code 0 $result.stderr
    let plan = $result.stdout | from json
    assert equal [$plan.current $plan.next] [null v0.1.0]
    assert equal ($plan.commits | get subject) ["Add skills" "Update dependency (#7)" "Previous release"]
    assert equal ($plan.commits | last | get files) [LICENSE]

    let result = release $fixture create v1.0.0 $fixture.notes $plan.sha none none
    assert equal $result.exit_code 0 $result.stderr
}

@test
def "release uses the highest version tag when GitHub has no release" [] {
    let fixture = release-fixture $in.home
    "" | save -f ($fixture.home | path join latest)
    ^git -C $fixture.origin tag v0.1.9 $fixture.head
    ^git -C $fixture.origin tag v99.0.0-rc1 $fixture.head
    ^git -C $fixture.repo config fetch.pruneTags false
    ^git -C $fixture.repo config remote.origin.pruneTags false
    ^git -C $fixture.repo tag v9.0.0

    let result = release $fixture plan patch
    assert equal $result.exit_code 0 $result.stderr
    let plan = $result.stdout | from json
    assert equal [$plan.current $plan.next] [v0.1.10 v0.1.11]
    assert equal ($plan.commits | get subject) ["Add skills" "Update dependency (#7)"]
}

@test
def "release plan refuses an empty release" [] {
    let fixture = release-fixture $in.home
    ^git -C $fixture.origin tag v0.1.11 $fixture.head
    "v0.1.11\n" | save -f ($fixture.home | path join latest)

    let result = release $fixture plan patch
    assert equal $result.exit_code 1
    assert str contains $result.stderr "no commits since v0.1.11"
}

@test
def "release create passes the planned commit and notes to GitHub as a draft" [] {
    let fixture = release-fixture $in.home
    ^git -C $fixture.origin tag other/v0.2.0 $fixture.head

    let result = release $fixture create v0.2.0 $fixture.notes ($fixture.head | str substring 0..<7) v0.1.10 $fixture.base
    assert equal $result.exit_code 0 $result.stderr
    assert equal ($result.stdout | str trim) https://example.test/release
    assert equal (open --raw ($fixture.home | path join gh-args) | lines) [
        release create v0.2.0 --draft --target $fixture.head --title v0.2.0
        --notes-file ($fixture.notes | path expand) --repo arbourd/skills
    ]
}

@test
def "release create requires the planned commit on clean main in sync with origin" [] {
    let fixture = release-fixture $in.home
    ^git -C $fixture.repo checkout -qb feature
    assert-create-refused $fixture v0.2.0 $fixture.head "not on main"

    ^git -C $fixture.repo checkout -q main
    ^git -C $fixture.repo commit --allow-empty -qm "Advance main"
    let head = ^git -C $fixture.repo rev-parse HEAD | str trim
    assert-create-refused $fixture v0.2.0 $fixture.head "rerun plan"
    assert-create-refused $fixture v0.2.0 $head "not in sync"

    "dirty" | save ($fixture.repo | path join untracked)
    assert-create-refused $fixture v0.2.0 $head "dirty"
}

@test
def "release create uses the GitHub default branch despite stale origin HEAD" [] {
    let fixture = release-fixture $in.home
    ^git -C $fixture.repo remote set-head origin main
    ^git -C $fixture.repo branch -qm main trunk
    ^git -C $fixture.repo push -q origin trunk
    "trunk\n" | save -f ($fixture.home | path join default-branch)
    let result = release $fixture create v0.2.0 $fixture.notes $fixture.head v0.1.10 $fixture.base
    assert equal $result.exit_code 0 $result.stderr

    rm ($fixture.home | path join gh-args)
    ^git -C $fixture.repo checkout -qb main
    assert-create-refused $fixture v0.2.0 $fixture.head "not on trunk"
}

@test
def "release create refuses when origin advances after planning" [] {
    let fixture = release-fixture $in.home
    let result = release $fixture plan minor
    assert equal $result.exit_code 0 $result.stderr
    let plan = $result.stdout | from json

    let other = $fixture.home | path join other
    ^git clone -q $fixture.origin $other --branch main
    ^git -C $other -c user.name=Human -c user.email=h@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null commit --allow-empty -qm "Advance origin"
    ^git -C $other push -q origin main

    assert-create-refused $fixture $plan.next $plan.sha "not in sync"
}

@test
def "release create refuses an existing draft or tag" [] {
    let fixture = release-fixture $in.home
    "v0.2.0\n" | save -f ($fixture.home | path join drafts)
    assert-create-refused $fixture v0.2.0 $fixture.head "release or draft"

    ^git -C $fixture.repo tag v0.2.0
    assert-create-refused $fixture v0.2.0 $fixture.head "tag v0.2.0 already exists"

    ^git -C $fixture.origin tag v0.1.11 $fixture.head
    assert-create-refused $fixture v0.1.11 $fixture.head "already exists on origin"
}

@test
def "release create requires a valid next version and nonempty notes" [] {
    let fixture = release-fixture $in.home
    assert-create-refused $fixture v0.02.0 $fixture.head "must look like v1.2.3"
    assert-create-refused $fixture v0.3.0 $fixture.head "is not a major, minor or patch bump"
    assert-create-refused $fixture v0.2.0 HEAD "must be a commit hash"

    "\n" | save -f $fixture.notes
    assert-create-refused $fixture v0.2.0 $fixture.head "notes file is empty"
}

@test
def "release create accepts a full SHA-256 plan hash" [] {
    let fixture = release-fixture $in.home --sha256
    let result = release $fixture plan minor
    assert equal $result.exit_code 0 $result.stderr
    let plan = $result.stdout | from json
    assert equal ($plan.sha | str length) 64
    let result = release $fixture create $plan.next $fixture.notes $plan.sha $plan.current $plan.base_sha
    assert equal $result.exit_code 0 $result.stderr
}

@test
def "release create refuses a changed reviewed base" [] {
    let fixture = release-fixture $in.home
    "" | save -f ($fixture.home | path join latest)
    let result = release $fixture plan minor
    assert equal $result.exit_code 0 $result.stderr
    let plan = $result.stdout | from json
    ^git -C $fixture.origin tag v0.1.11 $fixture.head
    assert-create-refused $fixture $plan.next $plan.sha "release base changed" --current $plan.current

    "v0.1.11\n" | save -f ($fixture.home | path join latest)
    assert-create-refused $fixture $plan.next $plan.sha "release base changed" --current $plan.current
}

@test
def "release refuses a stale branch with restricted fetch refspec" [] {
    let fixture = release-fixture $in.home
    ^git -C $fixture.repo config remote.origin.fetch "+refs/heads/other:refs/remotes/origin/other"
    ^git -C $fixture.origin branch other main
    ^git -C $fixture.origin update-ref refs/heads/main $fixture.base
    assert-create-refused $fixture v0.2.0 $fixture.head "not in sync"
    let result = release $fixture plan minor
    assert equal $result.exit_code 1
    assert str contains $result.stderr "not in sync"
}

@test
def "release create refuses a moved base tag" [] {
    let fixture = release-fixture $in.home
    let plan = (release $fixture plan minor).stdout | from json
    assert equal $plan.base_sha $fixture.base
    ^git -C $fixture.origin tag -f v0.1.10 $fixture.head
    ^git -C $fixture.repo fetch --tags --force origin
    assert-create-refused $fixture $plan.next $plan.sha "release base changed" --current $plan.current
    "" | save -f ($fixture.home | path join latest)
    assert-create-refused $fixture $plan.next $plan.sha "release base changed" --current $plan.current
}

@test
def "release create refuses hex ref names and unknown hashes" [] {
    let fixture = release-fixture $in.home
    let fake = if ($fixture.head | str starts-with abcdef0) { "abcdef1" } else { "abcdef0" }
    ^git -C $fixture.repo branch $fake
    assert-create-refused $fixture v0.2.0 $fake "rerun plan"
    ^git -C $fixture.repo branch -D $fake
    assert-create-refused $fixture v0.2.0 $fake "rerun plan"
}

@test
def "release plan includes merge PR and files" [] {
    let fixture = release-fixture $in.home
    do {
        cd $fixture.repo
        ^git checkout -qb topic
        "merged" | save merged.txt
        ^git add merged.txt
        ^git commit -qm "Add merged file"
        ^git checkout -q main
        ^git merge --no-ff -qm "Merge pull request #42 from team/topic" topic
        ^git push -q origin main
    }
    let result = release $fixture plan minor
    assert equal $result.exit_code 0 $result.stderr
    let commit = $result.stdout | from json | get commits.0
    assert equal ($commit | select pr files) {pr: 42, files: [merged.txt]}
}

@test
def "release plan propagates GitHub errors and refuses invalid latest versions" [] {
    let fixture = release-fixture $in.home
    "authentication failed" | save ($fixture.home | path join error)
    let result = release $fixture plan minor
    assert equal $result.exit_code 1
    assert str contains $result.stderr "authentication failed"
    assert-create-refused $fixture v0.2.0 $fixture.head "authentication failed"
    rm ($fixture.home | path join error)
    "release-2024" | save -f ($fixture.home | path join latest)
    let result = release $fixture plan minor
    assert equal $result.exit_code 1
    assert str contains $result.stderr "is not vX.Y.Z"
    assert-create-refused $fixture v0.2.0 $fixture.head "is not vX.Y.Z"
}

@test
def "release plan requires a clean default branch in sync with origin" [] {
    let fixture = release-fixture $in.home
    ^git -C $fixture.repo checkout -qb feature
    let result = release $fixture plan minor
    assert equal $result.exit_code 1
    assert str contains $result.stderr "not on main"
    ^git -C $fixture.repo checkout -q main
    "dirty" | save ($fixture.repo | path join untracked)
    let result = release $fixture plan minor
    assert equal $result.exit_code 1
    assert str contains $result.stderr "dirty"
}

@test
def "release create accepts null and empty first release base" [] {
    let fixture = release-fixture $in.home --first-release
    for value in ["null" ""] {
        let result = release $fixture create v0.1.0 $fixture.notes $fixture.head $value none
        assert equal $result.exit_code 0 $result.stderr
    }
}
