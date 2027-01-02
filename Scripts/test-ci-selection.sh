#!/usr/bin/env bash
# Tests Scripts/ci-selection.py against results written here, in the shape
# that Swift Testing writes for swift test --xunit-output: a selection that
# missed nothing, one that missed a test, a test that failed only in the full
# run, a selection that ran no test, and runs that wrote no results. Item 37
# of TODOs-Archive.md.
#
#   Scripts/test-ci-selection.sh
#
# Exits 0 when every case passes and 1 when one fails. CI runs it on Linux.
set -Eeuo pipefail

die() {
    echo "test-ci-selection: $*" >&2
    exit 1
}
trap 'die "a step failed at line $LINENO: $BASH_COMMAND"' ERR

script="$(cd "$(dirname "$0")" && pwd)/ci-selection.py" || die "cannot find the script's directory"
[ -x "$script" ] || die "no executable $script"
work="$(mktemp -d "${TMPDIR:-/tmp}/ci-selection-test.XXXXXX")" || die "cannot make a temporary directory"
trap 'rm -rf -- "$work"' EXIT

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

# results FILE CASE...: writes a run's results to FILE, one test for each
# CASE, written "classname name time" and "failed" after it for a failure.
results() {
    local file=$1 classname name time state
    shift
    {
        echo '<?xml version="1.0" encoding="UTF-8"?>'
        echo '<testsuites>'
        echo '  <testsuite name="TestResults" errors="0" tests="0" failures="0" skipped="0" time="0">'
        for test in "$@"; do
            read -r classname name time state <<< "$test"
            if [ "$state" = failed ]; then
                echo "    <testcase classname=\"$classname\" name=\"$name\" time=\"$time\" >"
                echo '      <failure message="Expectation failed: 1 == 2 (error)" />'
                echo '    </testcase>'
            else
                echo "    <testcase classname=\"$classname\" name=\"$name\" time=\"$time\" />"
            fi
        done
        echo '  </testsuite>'
        echo '</testsuites>'
    } > "$file"
}

results "$work/full.xml" "Core.Paths relative() 1.0" "Core.Paths absolute() 1.0" "CLI.Version readme() 2.0"
results "$work/selected.xml" "Core.Paths relative() 0.1" "Core.Paths absolute() 0.1"
T "$script" "$work/selected.xml" "$work/full.xml"
check "it counts the selected tests against the full run" 0 "^Selected 2 of the 3 tests the full run ran" "$st" "$out"
check "and gives their share of the full run's time" 0 "took 50% of its time \(2\.0 s of 4\.0 s" "$st" "$out"
check "with no failure, it missed none" 0 "^No test failed in the full run, so the selection missed none\.$" "$st" "$out"

results "$work/full.xml" "Core.Paths relative() 1.0 failed" "CLI.Version readme() 2.0 failed" "CLI.Help map() 1.0"
results "$work/selected.xml" "Core.Paths relative() 0.1 failed"
T "$script" "$work/selected.xml" "$work/full.xml"
check "a test that failed and wasn't selected is a miss" 0 "^\*\*Missed: 1\.\*\*" "$st" "$out"
check "and is named by its suite and function" 0 "^- \`CLI\.Version/readme\(\)\`$" "$st" "$out"
T grep -c "Core.Paths/relative()" <<< "$out"
check "a test the selection ran isn't listed as missed" 1 "^0$" "$st" "$out"

results "$work/full.xml" "Core.Paths relative() 1.0 failed" "CLI.Help map() 1.0"
results "$work/selected.xml" "Core.Paths relative() 0.1"
T "$script" "$work/selected.xml" "$work/full.xml"
check "a test that passed when selected and failed in the full run is reported apart" 0 "^1 passed in the selected run and failed in the full one" "$st" "$out"
check "and the selection missed none" 0 "ran each of them: it missed none\.$" "$st" "$out"

results "$work/full.xml" "Core.Paths relative() 1.0" "CLI.Help map() 1.0 failed"
results "$work/selected.xml"
T "$script" "$work/selected.xml" "$work/full.xml"
check "a selection of no test counts none" 0 "^Selected 0 of the 2 tests" "$st" "$out"
check "and misses each test that failed" 0 "^- \`CLI\.Help/map\(\)\`$" "$st" "$out"

T "$script" "$work/selected.xml" "$work/none.xml"
check "without the full run's results it says why nothing is compared" 0 "^The full run wrote no results" "$st" "$out"
T "$script" "$work/none.xml" "$work/full.xml"
check "without the selected run's results it says so" 0 "^The selected run wrote no results" "$st" "$out"
T "$script" "$work/none.xml" "$work/none.xml"
check "without either, it says nothing was built or a step failed" 0 "^Neither run wrote its results" "$st" "$out"

echo "<testsuites>" > "$work/broken.xml"
T "$script" "$work/selected.xml" "$work/broken.xml"
check "a file that isn't XML is an error" 2 "broken\.xml is not XML" "$st" "$out"
T "$script" "$work/selected.xml"
check "one file is a usage error" 2 "^Usage: ci-selection\.py" "$st" "$out"

echo "passed $pass, failed $failed"
if [ "$failed" -ne 0 ]; then
    exit 1
fi
