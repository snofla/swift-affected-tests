#!/usr/bin/env bash
# Tags a release and pushes the tag, which starts the release workflow
# (.github/workflows/release.yml). Run it on the Maintainer's machine, in this
# repository, once the release's pull request is merged:
#
#   Scripts/tag-release.sh            # tags Version.current, after asking
#   Scripts/tag-release.sh 0.1.3      # the same, if 0.1.3 is Version.current
#   Scripts/tag-release.sh --dry-run  # checks, and says what it would do
#
# The tag goes on the merge commit that set Version.current
# (Sources/AffectedTestsCLI/Version.swift), as earlier releases' tags do, even
# when main has moved on since. It refuses, and changes nothing, unless:
# - the checkout is on main, with nothing uncommitted, and main is up to date
#   with the remote's;
# - the version given, if any, is Version.current;
# - no tag of that name exists, here or on the remote, and the version is
#   later than every release tagged so far;
# - the commit that set it is a merge commit, whose CHANGELOG.md has the
#   version's section.
set -euo pipefail

usage() {
    cat <<'USAGE'
usage: Scripts/tag-release.sh [options] [VERSION]

Tags the merge commit that set Version.current with it, and pushes the tag.
VERSION, when given, must be Version.current.

options:
    -n, --dry-run       check, and say what would be tagged; tag nothing
    -y, --yes           don't ask before tagging and pushing
    --remote NAME       the remote to check against and push to (origin)
    -h, --help          this text
USAGE
}

fail() {
    echo "tag-release: $*" >&2
    exit 1
}

dry_run=false
yes=false
remote=origin
given=""
while [ $# -gt 0 ]; do
    case "$1" in
        -n|--dry-run) dry_run=true ;;
        -y|--yes) yes=true ;;
        --remote) remote="${2:?--remote needs a name}"; shift ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "unknown option: $1" >&2; echo >&2; usage >&2; exit 2 ;;
        *) [ -z "$given" ] || { usage >&2; exit 2; }; given="$1" ;;
    esac
    shift
done

cd "$(git rev-parse --show-toplevel)"
version_file=Sources/AffectedTestsCLI/Version.swift

# The checkout: main, clean, and the remote's main.
branch="$(git symbolic-ref --quiet --short HEAD || true)"
[ "$branch" = main ] || fail "check out main first (this is ${branch:-a detached HEAD})"
[ -z "$(git status --porcelain)" ] || fail "commit or stash what is uncommitted first"
git fetch --quiet --tags "$remote" main || fail "cannot fetch main from $remote"
[ "$(git rev-parse HEAD)" = "$(git rev-parse FETCH_HEAD)" ] \
    || fail "main differs from $remote's main; run: git pull --ff-only $remote main"

# The version, and the commit that set it.
version="$(grep -oE '"[0-9]+\.[0-9]+\.[0-9]+"' "$version_file" | head -1 | tr -d '"')"
[ -n "$version" ] || fail "no version found in $version_file"
[ -z "$given" ] || [ "$given" = "$version" ] || fail "$given is not Version.current, which is $version"
# The tag: new, and the latest release.
! git rev-parse --quiet --verify "refs/tags/$version" > /dev/null || fail "tag $version exists already"
[ -z "$(git ls-remote --tags "$remote" "refs/tags/$version")" ] || fail "tag $version exists on $remote already"
latest="$(git tag --list '[0-9]*.[0-9]*.[0-9]*' | sort -V | tail -1)"
if [ -n "$latest" ]; then
    [ "$(printf '%s\n%s\n' "$latest" "$version" | sort -V | tail -1)" = "$version" ] \
        || fail "$version is not later than $latest, the latest release"
fi

commit="$(git log -1 --first-parent --format=%H -- "$version_file")"
[ "$(git rev-list --parents -n 1 "$commit" | wc -w)" -eq 3 ] \
    || fail "$(git log -1 --format='%h %s' "$commit") set $version, and isn't a merge commit; a release is merged through a pull request"
grep -qxF "## $version" <<< "$(git show "$commit:CHANGELOG.md")" \
    || fail "CHANGELOG.md has no '## $version' section at $(git rev-parse --short "$commit")"

behind="$(git rev-list --count --first-parent "$commit..HEAD")"
echo "Tag $version on $(git log -1 --format='%h %s' "$commit")"
[ "$behind" -eq 0 ] || echo "  main has $behind commit(s) on it since, which are not in this release"
echo "  and push it to $remote, which starts the release workflow"
if $dry_run; then
    echo "dry run: nothing tagged"
    exit 0
fi
if ! $yes; then
    read -r -p "Tag and push? [y/N] " answer
    case "$answer" in
        y|Y|yes) ;;
        *) echo "nothing tagged"; exit 1 ;;
    esac
fi
git tag "$version" "$commit"
if ! git push --quiet "$remote" "refs/tags/$version"; then
    git tag --delete "$version" > /dev/null
    fail "pushing the tag failed; the local tag is removed again"
fi
echo "tagged and pushed $version"
