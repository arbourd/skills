#!/usr/bin/env nu

# Plans a release and scaffolds a draft GitHub release for the Git repository in the current directory.
#   nu release.nu plan <major|minor|patch>                                   (fetches tags; changes nothing else)
#   nu release.nu create <vX.Y.Z> <notes-file> <sha> <current> <base-sha>    (creates a draft GitHub release)
# RELEASE_GH overrides the gh binary, for tests.

const BUMPS = [major minor patch]

def fail [msg: string] { error make --unspanned {msg: $msg} }

def --wrapped run-in-repo [--allow-failure, bin: string, ...args: string] {
    let result = do { ^$bin ...$args } | complete
    if $result.exit_code != 0 and not $allow_failure {
        fail $"($bin) ($args | str join ' '): ($result.stderr | str trim)"
    }
    $result.stdout | str trim
}

def --wrapped repo-git [--allow-failure, ...args: string] {
    run-in-repo --allow-failure=$allow_failure git ...$args
}

def --wrapped gh-release [repo: string, ...args: string] {
    run-in-repo ($env.RELEASE_GH? | default gh) release ...$args --repo $repo
}

# A repo with no release or version tags starts from v0.0.0.
const FIRST = {tag: null, version: {major: 0, minor: 0, patch: 0}}

# GitHub must target the same repository as the Git checks.
def gh-repo [] {
    let url = repo-git config --get remote.origin.url
    let repo = $url | parse -r '^(?:https?://github\.com/|ssh://git@github\.com/|git@github\.com:)(?<repo>[^/:]+/[^/]+?)(?:\.git)?/?$' | get 0?.repo?
    if $repo == null { fail $"origin must be a github.com repository ($url)" }
    $repo
}

def version-parts [tag: string] {
    let parts = $tag | parse -r '^v(?<major>0|[1-9]\d*)\.(?<minor>0|[1-9]\d*)\.(?<patch>0|[1-9]\d*)$' | get 0?
    if $parts == null { return null }
    $parts | into int major minor patch
}

def latest-release [repo: string] {
    let result = do { ^($env.RELEASE_GH? | default gh) release view --json tagName --jq .tagName --repo $repo } | complete
    if $result.exit_code != 0 {
        if ($result.stderr | str contains "release not found") {
            let tags = repo-git ls-remote --tags --refs origin | lines | each {|line|
                let tag = $line | split row (char tab) | last | str replace "refs/tags/" ""
                let version = version-parts $tag
                if $version != null { $version | insert tag $tag }
            }
            if ($tags | is-empty) { return $FIRST }
            let latest = $tags | sort-by major minor patch | last
            return {tag: $latest.tag, version: ($latest | reject tag)}
        }
        fail $"gh release view: ($result.stderr | str trim)"
    }
    let tag = $result.stdout | str trim
    let version = version-parts $tag
    if $version == null { fail $"latest release ($tag) is not vX.Y.Z" }
    {tag: $tag, version: $version}
}

def bump [version: record, kind: string] {
    let major = $version.major
    let minor = $version.minor
    let patch = $version.patch
    match $kind {
        major => $"v($major + 1).0.0"
        minor => $"v($major).($minor + 1).0"
        patch => $"v($major).($minor).($patch + 1)"
    }
}

# Lists the files a commit changes, compared with its first parent for merges.
def commit-files [sha: string] {
    repo-git diff-tree --root -r --no-commit-id --name-only --diff-merges=first-parent $sha | lines
}

def default-branch [repo: string] {
    run-in-repo ($env.RELEASE_GH? | default gh) repo view --json defaultBranchRef --jq .defaultBranchRef.name $repo
}

def checked-head [repo: string, planned?: string] {
    let branch = default-branch $repo
    if (repo-git rev-parse --abbrev-ref HEAD) != $branch { fail $"not on ($branch)" }
    if (repo-git status --porcelain) != "" { fail "working tree is dirty" }
    repo-git fetch origin $"refs/heads/($branch)"
    let head = repo-git rev-parse HEAD
    if $planned != null and not ($head | str starts-with $planned) {
        fail $"HEAD is ($head), not the planned ($planned); rerun plan"
    }
    if $head != (repo-git rev-parse FETCH_HEAD) { fail $"($branch) is not in sync with origin/($branch)" }
    $head
}

def base-commit [tag: any] {
    if $tag != null { repo-git rev-parse --verify $"refs/tags/($tag)^{commit}" }
}

def "main plan" [kind: string] {
    if $kind not-in $BUMPS { fail "bump must be major, minor or patch" }
    let repo = gh-repo
    let sha = checked-head $repo
    repo-git fetch --tags origin
    let release = latest-release $repo
    let current = $release.tag
    let next = bump $release.version $kind
    let base_sha = base-commit $current
    let range = if $base_sha == null { $sha } else { $"($base_sha)..($sha)" }
    let commits = repo-git log $range --first-parent "--format=%h%x1f%an%x1f%s"
        | lines
        | split column (char --integer 0x1f) sha author subject
        | each {|commit|
            let match = $commit.subject | parse -r '(?:\(#(?<n>\d+)\)$|^Merge pull request #(?<merge>\d+) from )' | get 0?
            let pr = if ($match.n? | default "") != "" { $match.n } else { $match.merge? }
            let pr_number = if ($pr | default "") != "" { $pr | into int }
            $commit | insert pr $pr_number | insert files (commit-files $commit.sha)
        }
    if ($commits | is-empty) { fail $"no commits since ($current)" }
    {repo: $repo, current: $current, base_sha: $base_sha, next: $next, sha: $sha, commits: $commits} | to json
}

def "main create" [version: string, notes_file: path, sha: string, current: any, base_sha: string] {
    if (version-parts $version) == null { fail "version must look like v1.2.3" }
    if (open --raw $notes_file | str trim | is-empty) { fail "notes file is empty" }
    if $sha !~ '^[0-9a-f]{7,64}$' { fail "sha must be a commit hash" }

    let repo = gh-repo
    let head = checked-head $repo $sha
    if (repo-git tag --list $version) != "" { fail $"tag ($version) already exists" }
    if (repo-git ls-remote --tags origin $"refs/tags/($version)") != "" { fail $"tag ($version) already exists on origin" }

    repo-git fetch --tags origin
    let release = latest-release $repo
    let reviewed = if $current in [null "none" "null" ""] { null } else { $current }
    let reviewed_base = if $base_sha in [null "none" "null" ""] { null } else { $base_sha }
    if $release.tag != $reviewed or (base-commit $release.tag) != $reviewed_base { fail "release base changed; rerun plan" }
    if $version not-in ($BUMPS | each {|kind| bump $release.version $kind }) {
        fail $"($version) is not a major, minor or patch bump of ($release.tag | default v0.0.0)"
    }

    # A draft has no tag, so the tag checks above can't see an earlier draft of this version.
    let releases = gh-release $repo list --limit 1000 --json tagName --jq '.[].tagName' | lines
    if $version in $releases { fail $"a release or draft for ($version) already exists" }

    gh-release $repo create $version --draft --target $head --title $version --notes-file ($notes_file | path expand)
}

def main [] {
    fail "usage: release.nu plan <major|minor|patch> | create <vX.Y.Z> <notes-file> <sha> <current> <base-sha>"
}
