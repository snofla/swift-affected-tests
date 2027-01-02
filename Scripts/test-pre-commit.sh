#!/usr/bin/env bash
# Tests .githooks/pre-commit: a commit without Swift files, a machine without
# Swift, a violation refused and its fix allowed, the switch from the debug
# build to the release one that builds in the background, a second worktree
# that reuses the build, a stale build lock and a failed release build. It
# commits in a repository of its own, in a temporary directory that is
# removed afterwards, with this worktree's hook and checker copied into it;
# nothing here touches this repository.
#
#   Scripts/test-pre-commit.sh [--build <dir>]
#
# The builds go in a temporary directory too, unless --build names one to
# keep: the first run builds the checker for debug and for release, which
# takes minutes and fetches swift-syntax, and a run after it reuses them.
# Exits 0 when every case passes and 1 when one fails. It needs swift and
# git 2.28 or later, for git init -b. Item 97 of TODOs-Archive.md.
set -Eeuo pipefail

die() {
    echo "test-pre-commit: $*" >&2
    exit 1
}
trap 'die "a step failed at line $LINENO: $BASH_COMMAND"' ERR

root="$(cd "$(dirname "$0")/.." && pwd)" || die "cannot find the repository's root"
[ -x "$root/.githooks/pre-commit" ] || die "no executable $root/.githooks/pre-commit"
command -v swift > /dev/null || die "swift isn't installed"
work="$(mktemp -d "${TMPDIR:-/tmp}/pre-commit-test.XXXXXX")" || die "cannot make a temporary directory"
build="$work/build"
if [ "${1:-}" = "--build" ]; then
    [ -n "${2:-}" ] || die "--build needs a directory"
    mkdir -p "$2"
    build="$(cd "$2" && pwd)"
fi
export CONVENTIONS_BUILD="$build"

# stop: stops a release build that is still running, so that nothing the
# test started outlives it.
stop() {
    local pid
    pid="$(cat "$build/release.lock/pid" 2> /dev/null || true)"
    if [ -n "$pid" ]; then
        pkill -P "$pid" 2> /dev/null || true
        kill "$pid" 2> /dev/null || true
    fi
}
trap 'stop; cd / && rm -rf -- "$work"' EXIT
export GIT_AUTHOR_NAME=T GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=T GIT_COMMITTER_EMAIL=t@example.invalid
# The test's repository ignores the user's and the system's git settings.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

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

# commit FILE TEXT: writes TEXT to FILE, stages it and commits, with $out
# and $st as T keeps them.
commit() {
    mkdir -p "$(dirname "$1")"
    printf '%s\n' "$2" > "$1"
    git add "$1"
    T git commit -qm "$1"
}

# settle: waits, up to 20 minutes, for the release build to end.
settle() {
    local waited=0
    while [ -d "$build/release.lock" ] && [ "$waited" -lt 1200 ]; do
        sleep 5
        waited=$((waited + 5))
    done
    [ ! -d "$build/release.lock" ] || die "the release build still runs after 20 minutes"
}

# A repository with the checker's package, a module with one file, and the
# hook turned on.
repo="$work/repo"
git init -q -b main "$repo"
(cd "$root" && git ls-files -z -- Tools/Conventions) | (cd "$root" && xargs -0 tar -cf -) | (cd "$repo" && tar -xf -)
mkdir -p "$repo/.githooks"
cp "$root/.githooks/pre-commit" "$repo/.githooks/pre-commit"
cd "$repo"
mkdir -p Sources/Core Tests/CoreTests Plugins/Plugin
printf 'let one = 1\n' > Sources/Core/A.swift
printf 'let two = 2\n' > Tests/CoreTests/B.swift
printf 'let three = 3\n' > Plugins/Plugin/plugin.swift
printf '// swift-tools-version:6.2\n' > Package.swift
git add -A
git commit -qm start
git config core.hooksPath .githooks
resolved="$(git hash-object Tools/Conventions/Package.resolved)"
fresh=1
if [ "$(cat "$build/release.resolved" 2> /dev/null)" = "$resolved" ]; then
    fresh=0
fi

commit notes.md "notes"
check "a commit without Swift files isn't checked" 0 "^$" "$st" "$out"

mkdir -p "$work/bin"
ln -s "$(command -v git)" "$work/bin/git"
printf 'let four = 4\n' > Sources/Core/C.swift
git add Sources/Core/C.swift
T env PATH="$work/bin" git commit -qm "without swift"
check "without swift it lets the commit through, and says so" 0 "swift isn't installed" "$st" "$out"

commit Sources/Core/Bad.swift "let a = b!"
check "a violation refuses the commit" 1 "Bad.swift:1:10: \[ForceUnwrap\]" "$st" "$out"
check "the refusal says how to allow one" 1 "conventions:disable <Rule> -- <why>" "$st" "$out"
if [ "$fresh" -eq 1 ]; then
    check "the first commit starts the release build in the background" 1 "building the checker for release in the background" "$st" "$out"
fi

commit Sources/Core/Bad.swift "let a = 5"
check "the fixed file is committed" 0 "^conventions: no violations in 1 file$" "$st" "$out"

settle
T cat "$build/release.resolved"
check "the release build stamps the Package.resolved it was built from" 0 "^$resolved$" "$st" "$out"
rm -rf -- "$build/debug"
commit Sources/Core/D.swift "let d = 6"
check "once release is built, a commit uses it" 0 "^conventions: no violations in 1 file$" "$st" "$out"
T test ! -e "$build/debug"
check "and builds no debug checker" 0 "^$" "$st" "$out"

git worktree add -q -b other "$work/other"
cd "$work/other"
commit Sources/Core/W.swift "let w = 9"
check "a commit in another worktree is checked too" 0 "^conventions: no violations in 1 file$" "$st" "$out"
T grep -c "Compiling" "$build/release-hook.log"
check "and reuses the build, though its checker is at another path" 1 "^0$" "$st" "$out"
cd "$repo"

sleep 0 &
dead=$!
wait "$dead"
mkdir "$build/release.lock"
echo "$dead" > "$build/release.lock/pid"
rm -f -- "$build/release.resolved"
commit Sources/Core/E.swift "let e = 7"
check "a lock left by a stopped build is taken over" 0 "building the checker for release in the background" "$st" "$out"
settle

echo "$resolved" > "$build/release.failed"
rm -f -- "$build/release.resolved"
commit Sources/Core/F.swift "let f = 8"
check "after a failed release build it uses debug, and says where the log is" 0 "the release build failed" "$st" "$out"
rm -f -- "$build/release.failed"

go_back="$(git rev-parse HEAD)"
commit Sources/Core/G.swift "let g = h!"
check "with the release build gone stale, a violation is still refused" 1 "\[ForceUnwrap\]" "$st" "$out"
settle
git reset -q --hard "$go_back"

cd /
echo "passed $pass, failed $failed"
if [ "$failed" -ne 0 ]; then
    exit 1
fi
