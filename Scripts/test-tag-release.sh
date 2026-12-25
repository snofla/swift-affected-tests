#!/usr/bin/env bash
# Tests Scripts/tag-release.sh: each refusal, and a run that checks out main,
# fast-forwards it, tags and pushes. Each case builds a repository of its own,
# with a bare repository as its origin, in a temporary directory that is
# removed afterwards; nothing here touches this repository or its remote.
#
#   Scripts/test-tag-release.sh
#
# Exits 0 when every case passes and 1 when one fails. Building a case's
# repositories stops the run at once, saying where, when a step fails. CI runs
# it on Linux; it needs git 2.28 or later, for git init -b.
set -Eeuo pipefail

die() {
    echo "test-tag-release: $*" >&2
    exit 1
}
trap 'die "a step failed at line $LINENO: $BASH_COMMAND"' ERR

script="$(cd "$(dirname "$0")" && pwd)/tag-release.sh" || die "cannot find the script's directory"
[ -x "$script" ] || die "no executable $script"
work="$(mktemp -d "${TMPDIR:-/tmp}/tag-release-test.XXXXXX")" || die "cannot make a temporary directory"
trap 'cd / && rm -rf -- "$work"' EXIT
export GIT_AUTHOR_NAME=T GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=T GIT_COMMITTER_EMAIL=t@example.invalid
# The tests' repositories ignore the user's and the system's git settings.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

go() {
    cd "$1" || die "cannot change to $1"
}

pass=0
failed=0
# check NAME STATUS PATTERN ACTUAL-STATUS OUTPUT: the status is STATUS, and a
# line of OUTPUT matches PATTERN, an extended regular expression.
check() {
    if [ "$4" -eq "$2" ] && grep -qE -- "$3" <<< "$5"; then
        pass=$((pass + 1))
        echo "ok   $1"
    else
        failed=$((failed + 1))
        echo "FAIL $1 (status $4, want $2; want /$3/)"
        while IFS= read -r line; do echo "     | $line"; done <<< "$5"
    fi
}

# T COMMAND...: runs it, and keeps its output, both streams, in $out and its
# status in $st.
T() {
    if out="$("$@" 2>&1)"; then st=0; else st=$?; fi
}

# A fresh origin with 0.2.0 tagged and release 0.3.0 merged after it, and a
# clone on a branch, feature, whose main is one commit behind origin's.
setup() {
    go "$work"
    rm -rf -- origin.git seed clone
    git init -q --bare -b main origin.git
    git init -q -b main seed
    go seed
    mkdir -p Sources/AffectedTestsCLI Scripts
    cp "$script" Scripts/tag-release.sh
    printf 'x\n        "0.2.0"\n' > Sources/AffectedTestsCLI/Version.swift
    printf '# Changelog\n\n## 0.2.0\n' > CHANGELOG.md
    git add -A
    git commit -qm one
    git tag 0.2.0
    git switch -qc release
    printf 'x\n        "0.3.0"\n' > Sources/AffectedTestsCLI/Version.swift
    printf '# Changelog\n\n## 0.3.0\n\n## 0.2.0\n' > CHANGELOG.md
    git commit -qam release
    git switch -q main
    git merge -q --no-ff -m "Merge release" release
    git remote add origin "$work/origin.git"
    git push -q origin main 0.2.0
    git clone -q "$work/origin.git" "$work/clone"
    go "$work/clone"
    git reset -q --hard HEAD~1
    git switch -qc feature
}

# release NAME VERSION CHANGELOG MERGE: a commit on origin's main that sets
# VERSION and CHANGELOG.md, merged from a branch NAME when MERGE is true.
release() {
    go "$work/seed"
    if $4; then git switch -qc "$1"; fi
    printf 'x\n        "%s"\n' "$2" > Sources/AffectedTestsCLI/Version.swift
    printf '%s\n' "$3" > CHANGELOG.md
    git commit -qam "$1"
    if $4; then
        git switch -q main
        git merge -q --no-ff -m "Merge $1" "$1"
    fi
    git push -q origin main
    go "$work/clone"
}

# The tag 0.3.0, here and on origin: nothing when there is none.
tagged() {
    git tag --list 0.3.0
    git ls-remote --tags origin 0.3.0
}

setup
T Scripts/tag-release.sh --dry-run
check "a dry run says it would check out main" 0 "Would check out main \(this is feature\)" "$st" "$out"
check "and fast-forward it" 0 "Would fast-forward main to origin's main, .* Merge release" "$st" "$out"
check "and tag the release's merge commit" 0 "^Tag 0.3.0 on .* Merge release" "$st" "$out"
check "a dry run leaves the branch" 0 "^feature$" 0 "$(git branch --show-current)"
check "and tags nothing" 0 "^$" 0 "$(tagged)"
T Scripts/tag-release.sh --yes
check "a run checks out main" 0 "Checked out main \(was feature\)" "$st" "$out"
check "and fast-forwards it" 0 "Fast-forwarded main to origin's main" "$st" "$out"
check "and pushes the tag" 0 "tagged and pushed 0.3.0" "$st" "$out"
check "the checkout is main, at origin's main" 0 "^main $(git rev-parse origin/main)$" 0 \
    "$(git branch --show-current) $(git rev-parse HEAD)"
check "origin's tag is on the merge commit" 0 "^$(git rev-parse origin/main)" 0 \
    "$(git ls-remote --tags origin refs/tags/0.3.0)"
T Scripts/tag-release.sh --yes
check "a second run refuses the tag it made" 1 "tag 0.3.0 exists already" "$st" "$out"

setup
echo changed >> CHANGELOG.md
T Scripts/tag-release.sh --yes
check "an uncommitted change refuses" 1 "commit or stash what is uncommitted first" "$st" "$out"
check "and leaves the branch" 0 "^feature$" 0 "$(git branch --show-current)"
git checkout -q -- CHANGELOG.md
touch new.txt
T Scripts/tag-release.sh --yes
check "an untracked file refuses" 1 "\?\? new.txt" "$st" "$out"
rm new.txt

setup
git switch -q main
git switch -qc a
echo a > f
git add f
git commit -qm a
git switch -q main
git switch -qc b
echo b > f
git add f
git commit -qm b
git merge -q a > /dev/null 2>&1 || true
git add f
T Scripts/tag-release.sh --yes
check "a merge in progress refuses" 1 "a merge is in progress" "$st" "$out"
git merge --abort
git rebase -q a > /dev/null 2>&1 || true
T Scripts/tag-release.sh --yes
check "a rebase in progress refuses" 1 "a rebase is in progress" "$st" "$out"
git rebase --abort

setup
git switch -q main
echo local > l
git add l
git commit -qm "local only"
git switch -q feature
T Scripts/tag-release.sh --yes
check "a main with a commit origin's hasn't refuses" 1 \
    "main has commits that origin's main hasn't.*local only" "$st" "$out"
check "and leaves the branch" 0 "^feature$" 0 "$(git branch --show-current)"
T Scripts/tag-release.sh --dry-run
check "a dry run refuses it too" 1 "can't be fast-forwarded" "$st" "$out"

setup
git branch -qD main
T Scripts/tag-release.sh --dry-run
check "without a main, a dry run says it would create it" 0 "Would create main at origin's main" "$st" "$out"
T Scripts/tag-release.sh --yes
check "and a run creates it" 0 "Checked out main \(was feature\)" "$st" "$out"
check "and tags" 0 "tagged and pushed 0.3.0" "$st" "$out"
check "and main tracks origin's" 0 "^origin/main$" 0 "$(git rev-parse --abbrev-ref 'main@{upstream}')"

setup
git switch -q --detach
T Scripts/tag-release.sh --dry-run
check "a detached HEAD is named" 0 "Would check out main \(this is a detached HEAD\)" "$st" "$out"

setup
git switch -q main
git merge -q --ff-only origin/main
T Scripts/tag-release.sh --dry-run
check "on main at origin's main, a dry run says only the tag" 0 "^Tag 0.3.0" "$st" "$out"
check "and nothing about the checkout" 0 "^0$" 0 "$(grep -c '^Would' <<< "$out" || true)"

setup
git switch -q main
git worktree add -q "$work/wt" feature
go "$work/wt"
T Scripts/tag-release.sh --yes
check "with main checked out in another worktree, a run refuses" 1 \
    "main is checked out in $work/clone; run the script there" "$st" "$out"
check "and leaves the branch" 0 "^feature$" 0 "$(git branch --show-current)"
check "and tags nothing" 0 "^$" 0 "$(tagged)"
T Scripts/tag-release.sh --dry-run
check "a dry run refuses too" 1 "main is checked out in" "$st" "$out"
go "$work/clone"
git worktree remove --force "$work/wt"

setup
T Scripts/tag-release.sh --remote nowhere --dry-run
check "an unknown remote refuses" 1 "no remote named nowhere" "$st" "$out"
git remote add broken "$work/none.git"
T Scripts/tag-release.sh --remote broken --dry-run
check "a remote that can't be fetched refuses" 1 "cannot fetch main and its tags from broken" "$st" "$out"

setup
echo other > other
git add other
git commit -qm other
git tag -f 0.2.0 > /dev/null
T Scripts/tag-release.sh --dry-run
check "a local tag that differs from origin's refuses" 1 "cannot fetch main and its tags from origin" "$st" "$out"

setup
T Scripts/tag-release.sh 0.3.1 --dry-run
check "a version that isn't Version.current refuses" 1 "0.3.1 is not Version.current, which is 0.3.0" "$st" "$out"
T Scripts/tag-release.sh 0.3.0 --dry-run
check "the version that is, is taken" 0 "^Tag 0.3.0" "$st" "$out"

setup
git tag 0.9.0
T Scripts/tag-release.sh --dry-run
check "a version below the latest release refuses" 1 "0.3.0 is not later than 0.9.0" "$st" "$out"

setup
git push -q origin "$(git rev-parse feature):refs/tags/0.3.0"
T Scripts/tag-release.sh --dry-run
check "a tag on origin refuses" 1 "tag 0.3.0 exists already" "$st" "$out"

setup
release direct 0.4.0 "## 0.4.0" false
T Scripts/tag-release.sh --dry-run
check "a release that isn't a merge commit refuses" 1 "direct set 0.4.0, and isn't a merge commit" "$st" "$out"

setup
release r2 0.4.0 "## 0.3.0" true
T Scripts/tag-release.sh --dry-run
check "a release without its changelog section refuses" 1 "CHANGELOG.md has no '## 0.4.0' section" "$st" "$out"

setup
release r3 four "## four" true
T Scripts/tag-release.sh --dry-run
check "a Version.swift without a version refuses" 1 "no version found" "$st" "$out"

setup
go "$work/seed"
echo after > after
git add after
git commit -qm after
git push -q origin main
go "$work/clone"
T Scripts/tag-release.sh --dry-run
check "commits after the release are counted" 0 "main has 1 commit\(s\) on it since" "$st" "$out"

setup
T Scripts/tag-release.sh < /dev/null
check "no answer at the prompt tags nothing" 1 "nothing tagged: no answer" "$st" "$out"
check "but main is checked out" 0 "^main$" 0 "$(git branch --show-current)"
check "and nothing is tagged" 0 "^$" 0 "$(tagged)"
T bash -c 'echo n | Scripts/tag-release.sh'
check "answering no tags nothing" 1 "^nothing tagged$" "$st" "$out"
T bash -c 'echo y | Scripts/tag-release.sh'
check "answering y tags" 0 "tagged and pushed 0.3.0" "$st" "$out"

setup
# A hook on origin that refuses every tag; $r is the hook's, not this script's.
# shellcheck disable=SC2016
printf '#!/bin/sh\nwhile read o n r; do case "$r" in refs/tags/*) echo "no tags"; exit 1;; esac; done\n' \
    > "$work/origin.git/hooks/pre-receive"
chmod +x "$work/origin.git/hooks/pre-receive"
T Scripts/tag-release.sh --yes
check "a refused push says so" 1 "pushing the tag failed; the local tag is removed again" "$st" "$out"
check "and leaves no tag" 0 "^$" 0 "$(tagged)"

T Scripts/tag-release.sh --remote
check "--remote without a name is a usage error" 2 "--remote needs a name" "$st" "$out"
T Scripts/tag-release.sh --bogus
check "an unknown option is a usage error" 2 "unknown option: --bogus" "$st" "$out"
T Scripts/tag-release.sh 1.0.0 2.0.0
check "two versions are a usage error" 2 "more than one version given" "$st" "$out"
T Scripts/tag-release.sh --help
check "--help prints the usage" 0 "Checks out main and fast-forwards" "$st" "$out"
mkdir -p "$work/norepo"
go "$work/norepo"
T "$work/clone/Scripts/tag-release.sh" --dry-run
check "outside a repository it refuses" 1 "not inside a git repository" "$st" "$out"

go /
echo "passed $pass, failed $failed"
if [ "$failed" -ne 0 ]; then
    exit 1
fi
