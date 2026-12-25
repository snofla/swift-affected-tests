#!/usr/bin/env bash
# Tags a release and pushes the tag, which starts the release workflow
# (.github/workflows/release.yml). Run it on the Maintainer's machine, in this
# repository, once the release's pull request is merged:
#
#   Scripts/tag-release.sh            # tags Version.current, after asking
#   Scripts/tag-release.sh 0.1.3      # the same, if 0.1.3 is Version.current
#   Scripts/tag-release.sh --dry-run  # checks, and says what it would do
#
# It first fetches the remote's main and its tags, checks out main, and
# fast-forwards it to the remote's main, creating main from it if there is
# none; --dry-run only says what it would do there, and changes nothing.
#
# The tag goes on the merge commit that set Version.current
# (Sources/AffectedTestsCLI/Version.swift), as earlier releases' tags do, even
# when main has moved on since. It refuses, and tags nothing, unless:
# - nothing is uncommitted, and no merge, rebase, cherry-pick, revert or
#   bisect is in progress;
# - main isn't checked out in another worktree;
# - main has no commit that the remote's main hasn't, so that it can be
#   fast-forwarded;
# - the version given, if any, is Version.current;
# - no tag of that name exists, here or on the remote, and the version is
#   later than every release tagged so far;
# - the commit that set it is a merge commit, whose CHANGELOG.md has the
#   version's section.
# After pushing, it checks that the remote has the tag on that commit.
set -euo pipefail

usage() {
    cat <<'USAGE'
usage: Scripts/tag-release.sh [options] [VERSION]

Checks out main and fast-forwards it to the remote's main, then tags the merge
commit that set Version.current with it, and pushes the tag. VERSION, when
given, must be Version.current.

options:
    -n, --dry-run       check, and say what would be checked out and tagged;
                        change nothing but the fetched refs
    -y, --yes           don't ask before tagging and pushing
    --remote NAME       the remote to fetch from and push to (origin)
    -h, --help          this text
USAGE
}

fail() {
    echo "tag-release: $*" >&2
    exit 1
}

# A command that fails without a check of its own stops the script, and says
# where, rather than exiting without a word.
trap 'fail "unexpected failure at line $LINENO: $BASH_COMMAND"' ERR

dry_run=false
yes=false
remote=origin
given=""
while [ $# -gt 0 ]; do
    case "$1" in
        -n|--dry-run) dry_run=true ;;
        -y|--yes) yes=true ;;
        --remote)
            [ $# -ge 2 ] && [ -n "$2" ] || { echo "--remote needs a name" >&2; usage >&2; exit 2; }
            remote="$2"
            shift
            ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "unknown option: $1" >&2; echo >&2; usage >&2; exit 2 ;;
        *)
            [ -z "$given" ] || { echo "more than one version given" >&2; usage >&2; exit 2; }
            given="$1"
            ;;
    esac
    shift
done

top="$(git rev-parse --show-toplevel 2> /dev/null)" || fail "not inside a git repository"
cd "$top" || fail "cannot change to $top"
version_file=Sources/AffectedTestsCLI/Version.swift

# A commit's short hash and subject, for messages.
short() {
    git log -1 --format='%h %s' "$1" || echo "$1"
}

# The working tree: nothing uncommitted, nothing in progress.
for state in MERGE_HEAD:merge rebase-merge:rebase rebase-apply:rebase \
    CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert BISECT_LOG:bisect; do
    path="$(git rev-parse --git-path "${state%%:*}")" || fail "cannot read git's state"
    [ ! -e "$path" ] || fail "a ${state#*:} is in progress; finish or abort it first"
done
status="$(git status --porcelain)" || fail "cannot read git status"
[ -z "$status" ] || fail "commit or stash what is uncommitted first:
$status"

# The remote's main, and its tags.
git remote get-url "$remote" > /dev/null 2>&1 || fail "no remote named $remote"
git fetch --quiet --tags "$remote" main \
    || fail "cannot fetch main and its tags from $remote (a local tag that differs from the remote's also stops the fetch)"
target="$(git rev-parse --verify --quiet 'FETCH_HEAD^{commit}')" \
    || fail "fetching from $remote gave no commit for main"

# The checkout: main, at the remote's main. Main checked out in another
# worktree can't be checked out here, so the script runs there.
worktrees="$(git worktree list --porcelain)" || fail "cannot list the worktrees"
elsewhere="$(awk -v top="$top" '/^worktree /{ path = substr($0, 10) }
    $0 == "branch refs/heads/main" && path != top { print path }' <<< "$worktrees")"
[ -z "$elsewhere" ] || fail "main is checked out in $elsewhere; run the script there"
branch="$(git symbolic-ref --quiet --short HEAD || true)"
local_main=""
if git show-ref --verify --quiet refs/heads/main; then
    local_main="$(git rev-parse --verify 'refs/heads/main^{commit}')" || fail "cannot read main"
    git merge-base --is-ancestor "$local_main" "$target" \
        || fail "main has commits that $remote's main hasn't, so it can't be fast-forwarded; main is at $(short "$local_main")"
fi
if $dry_run; then
    [ "$branch" = main ] || echo "Would check out main (this is ${branch:-a detached HEAD})"
    if [ -z "$local_main" ]; then
        echo "Would create main at $remote's main, $(short "$target")"
    elif [ "$local_main" != "$target" ]; then
        echo "Would fast-forward main to $remote's main, $(short "$target")"
    fi
else
    if [ "$branch" != main ]; then
        if [ -n "$local_main" ]; then
            git switch --quiet main || fail "cannot check out main"
        else
            git switch --quiet --create main "$target" || fail "cannot create main at $remote's main"
            git branch --quiet --set-upstream-to="$remote/main" main 2> /dev/null \
                || echo "  main tracks no remote branch: $remote/main is not fetched here"
        fi
        echo "Checked out main (was ${branch:-a detached HEAD})"
    fi
    head="$(git rev-parse --verify 'HEAD^{commit}')" || fail "cannot read HEAD"
    if [ "$head" != "$target" ]; then
        git merge --quiet --ff-only "$target" || fail "cannot fast-forward main to $remote's main"
        echo "Fast-forwarded main to $remote's main, $(short "$target")"
    fi
    head="$(git rev-parse --verify 'HEAD^{commit}')" || fail "cannot read HEAD"
    [ "$head" = "$target" ] || fail "main is not at $remote's main after fast-forwarding it"
fi

# The version, read from the remote's main, which the checkout now is.
source="$(git show "$target:$version_file" 2> /dev/null)" || fail "$remote's main has no $version_file"
version="$(grep -oE '"[0-9]+\.[0-9]+\.[0-9]+"' <<< "$source" | head -1 | tr -d '"' || true)"
[ -n "$version" ] || fail "no version found in $version_file"
[ -z "$given" ] || [ "$given" = "$version" ] || fail "$given is not Version.current, which is $version"

# The tag: new, here and on the remote, and the latest release.
! git rev-parse --quiet --verify "refs/tags/$version" > /dev/null || fail "tag $version exists already"
remote_tag="$(git ls-remote --tags "$remote" "refs/tags/$version")" || fail "cannot list the tags on $remote"
[ -z "$remote_tag" ] || fail "tag $version exists on $remote already"
tags="$(git tag --list '[0-9]*.[0-9]*.[0-9]*')" || fail "cannot list the tags"
latest="$(sort -V <<< "$tags" | tail -1)"
if [ -n "$latest" ]; then
    [ "$(printf '%s\n%s\n' "$latest" "$version" | sort -V | tail -1)" = "$version" ] \
        || fail "$version is not later than $latest, the latest release"
fi

# The commit that set it: a merge commit, with the version's changelog.
commit="$(git log -1 --first-parent --format=%H "$target" -- "$version_file")" \
    || fail "cannot read the history of $version_file"
[ -n "$commit" ] || fail "no commit on main sets $version_file"
parents="$(git rev-list --parents -n 1 "$commit")" || fail "cannot read the parents of $commit"
[ "$(wc -w <<< "$parents")" -eq 3 ] \
    || fail "$(short "$commit") set $version, and isn't a merge commit; a release is merged through a pull request"
changelog="$(git show "$commit:CHANGELOG.md" 2> /dev/null)" || fail "no CHANGELOG.md at $(short "$commit")"
grep -qxF "## $version" <<< "$changelog" \
    || fail "CHANGELOG.md has no '## $version' section at $(short "$commit")"

behind="$(git rev-list --count --first-parent "$commit..$target")" \
    || fail "cannot count main's commits since $(short "$commit")"
echo "Tag $version on $(short "$commit")"
[ "$behind" -eq 0 ] || echo "  main has $behind commit(s) on it since, which are not in this release"
echo "  and push it to $remote, which starts the release workflow"
if $dry_run; then
    echo "dry run: nothing checked out or tagged"
    exit 0
fi
if ! $yes; then
    answer=""
    read -r -p "Tag and push? [y/N] " answer || { echo; echo "nothing tagged: no answer"; exit 1; }
    case "$answer" in
        y|Y|yes) ;;
        *) echo "nothing tagged"; exit 1 ;;
    esac
fi
git tag "$version" "$commit" || fail "cannot create tag $version"
if ! git push --quiet "$remote" "refs/tags/$version"; then
    git tag --delete "$version" > /dev/null \
        || fail "pushing the tag failed, and so did removing it here; run: git tag --delete $version"
    fail "pushing the tag failed; the local tag is removed again"
fi
pushed="$(git ls-remote --tags "$remote" "refs/tags/$version")" \
    || fail "pushed $version, but cannot list $remote's tags to check it"
[ "${pushed%%[[:space:]]*}" = "$commit" ] \
    || fail "pushed $version, but $remote's tag is not on $(short "$commit"): ${pushed:-none}"
echo "tagged and pushed $version"
