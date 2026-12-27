#!/usr/bin/env bash
# Fails when a Swift file outside AffectedTestsCore names the selector as a
# bare `Selector` where a type is written: on macOS, Foundation's Objective-C
# `Selector` makes it ambiguous, and a build on Linux doesn't show it. Lists
# each such line. CONVENTIONS.md, "`Selector` is written in full where a type
# is named, outside its module", says why.
#
#   Scripts/check-selector-type.sh
#
# Exits 0 when there is none, 1 when there is one, and 2 when grep fails,
# such as a grep without -P: a failure never reads as none found.
set -euo pipefail

cd "$(dirname "$0")/.."

# A type follows ->, :, < or [; a call, Selector(…), is followed by `(`, and
# resolves on macOS by its labels.
status=0
matches="$(grep -rnP '(->|:|<|\[)\s*Selector\b(?!\()' Sources Tests Plugins --include='*.swift')" || status=$?
if ((status > 1)); then
    echo "check-selector-type: grep failed with status $status; it needs -P, as GNU grep has" >&2
    exit 2
fi

# Inside AffectedTestsCore, the module's own Selector is meant.
found="$(printf '%s\n' "$matches" | grep -v '^Sources/AffectedTestsCore/' || true)"
if [[ -n "$found" ]]; then
    echo "$found" >&2
    echo "check-selector-type: write AffectedTestsCore.Selector where a type is named, as CONVENTIONS.md says" >&2
    exit 1
fi
echo "check-selector-type: every Selector named as a type outside AffectedTestsCore is written in full"
