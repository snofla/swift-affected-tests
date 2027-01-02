#!/usr/bin/env bash
#
# Coverage of the whole affected-tests package, on the machine it runs on
# (macOS or Linux), with the exclusions in coverage-exclusions.md applied and
# their reasons printed.
#
#   Scripts/coverage.sh [--docker] [--min PERCENT] [--uncovered] [--verbose]
#                       [--exclusions-only] [--lcov] [--badge FILE]
#                       [--disable-default-traits]
#                                           (the floor is 90% by default)

set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

REPORT="Scripts/coverage-report.py"
EXCLUSIONS="Scripts/coverage-exclusions.md"
IMAGE="affected-tests-coverage"
# The Maintainer's floor is 90% of lines, regions and functions alike (item
# 15). Override with --min; --verbose lists every excluded function,
# --exclusions-only skips the table.
MIN="90"
EXTRA=()
DOCKER=""
LCOV=""
# Passed to every swift command: the package's traits (item 26).
TRAITS=()
XUNIT=()
ARGUMENTS=("$@")

usage() {
    cat <<'USAGE'
Coverage of the whole affected-tests package: every test, one figure per
file, on the machine this runs on.

    Scripts/coverage.sh [options]

Runs every test with coverage instrumentation, one test at a time (`swift test
--enable-code-coverage --no-parallel`), and prints a table from that run's
profile, with the exclusions in Scripts/coverage-exclusions.md applied and
their reasons shown.
Lines, regions and functions must each reach the floor.

Every Swift file under Sources/ and Plugins/ is accounted for: measured, or
named in the exclusions as not measured, with its reason. A file that no test
reaches and no exclusion names fails the run.

Needs Swift and python3. Where Swift isn't installed, as in a Claude cloud
session, --docker runs the same measurement on Linux, in the swift:6.2 image
with python3 added (Scripts/coverage.Dockerfile), built once and kept by
Docker.

Builds into .build/coverage/macos or .build/coverage/linux, apart from the
usual build, so the first run builds from scratch. The test log is left
there, as test.log, replaced on every run.

Options:
    --docker            measure on Linux, in Docker
    --min PERCENT       fail below this line, region or function coverage
                        (default 90)
    --uncovered         below the table, list each file's uncovered lines,
                        as ranges, and the functions that never ran
    --verbose           list every excluded function, names shortened
    --badge FILE        also write a shields.io endpoint badge to FILE, relative
                        to the repository's root: the line coverage, green if
                        the run passed and red if it failed (CI uses it)
    --exclusions-only   print the exclusions and skip the table
    --xunit FILE        also write the tests' results, as `swift test
                        --xunit-output FILE` does, relative to the repository's
                        root: Swift Testing's go to FILE with -swift-testing
                        before its extension (CI compares them with the
                        selected run's, row 37)
    --lcov              write LCOV to standard output, for a coverage service,
                        and everything else to standard error; see LCOV below
    --disable-default-traits
                        build without the package's default traits, as
                        `swift build --disable-default-traits` does: the tool
                        without its SyntaxScanner
    -h, --help          this text

Exit status:
    0   lines, regions and functions all met the floor
    1   coverage below --min, no lines measured, a source that no test
        reaches and no exclusion names, the build or a test failed, or Docker
        failed
    2   the exclusions file is unusable: a pattern with no reason, a pattern
        matching nothing, or a demangler failure; or an unknown option

LCOV:
    With --lcov, standard output holds nothing but LCOV, and the table and
    every message go to standard error. The records start with a TN: line
    naming the platform, macos or linux, and the SF: paths are relative to
    the repository, as Sources/AffectedTestsCore/Selector.swift. The LCOV is
    llvm-cov's own: the exclusions are not applied to it, and its LF and LH
    count more lines than the table does. The floor and the exit status are
    the same as without --lcov: the LCOV is written below the floor too, and
    the run then exits 1.

Examples:
    Scripts/coverage.sh                     # the usual run
    Scripts/coverage.sh --docker            # in a Claude cloud session
    Scripts/coverage.sh --uncovered         # what is left to test, per file
    Scripts/coverage.sh --verbose           # with every excluded function
    Scripts/coverage.sh --min 95            # a stricter floor
    Scripts/coverage.sh --exclusions-only   # review the exclusions alone
    Scripts/coverage.sh --lcov > coverage.info   # LCOV for a coverage service
    Scripts/coverage.sh --disable-default-traits # the tool without SyntaxScanner
USAGE
}

while [ $# -gt 0 ]; do
    case "$1" in
        --docker) DOCKER=1; shift ;;
        --min) MIN="${2:?--min needs a percentage}"; shift 2 ;;
        --uncovered|--verbose|--exclusions-only) EXTRA+=("$1"); shift ;;
        --badge) EXTRA+=("$1" "${2:?--badge needs a file}"); shift 2 ;;
        --xunit) XUNIT=("--xunit-output" "${2:?--xunit needs a file}"); shift 2 ;;
        --lcov) LCOV=1; shift ;;
        --disable-default-traits) TRAITS=("$1"); shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "unknown option: $1" >&2; echo >&2; usage >&2; exit 2 ;;
    esac
done

# With --docker, the script runs itself again inside the image, without
# --docker. The repository is mounted at its own path, so the paths in the
# report and the build's caches are the same in every run; so is git's own
# directory, which a worktree keeps outside itself.
if [ -n "$DOCKER" ]; then
    INNER=()
    for argument in ${ARGUMENTS[@]+"${ARGUMENTS[@]}"}; do
        [ "$argument" = "--docker" ] || INNER+=("$argument")
    done
    echo "Building the $IMAGE image, unless Docker has it already…" >&2
    docker build -q -t "$IMAGE" -f Scripts/coverage.Dockerfile Scripts > /dev/null || {
        echo "error: docker could not build $IMAGE" >&2; exit 1
    }
    MOUNTS=(-v "$PWD:$PWD")
    GIT_COMMON="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"
    case "$GIT_COMMON" in
        ""|"$PWD"/*) ;;
        *) MOUNTS+=(-v "$GIT_COMMON:$GIT_COMMON") ;;
    esac
    exec docker run --rm "${MOUNTS[@]}" -w "$PWD" "$IMAGE" \
        bash -c 'git config --global --add safe.directory "*"; exec Scripts/coverage.sh "$@"' \
        coverage.sh ${INNER[@]+"${INNER[@]}"}
fi

# With --lcov, standard output is kept as descriptor 3 for the LCOV, and
# everything else the script and its commands print goes to standard error, so
# no message reaches the LCOV.
if [ -n "$LCOV" ]; then
    exec 3>&1 1>&2
fi

case "$(uname -s)" in
    Darwin)
        PLATFORM="macos"; LABEL="macOS"
        LLVM_COV=(xcrun llvm-cov)
        SWIFT_DEMANGLE="$(xcrun --find swift-demangle)" \
            || { echo "error: xcrun cannot find swift-demangle" >&2; exit 2; }
        ;;
    *)
        PLATFORM="linux"; LABEL="Linux"
        LLVM_COV=(llvm-cov)
        SWIFT_DEMANGLE="$(command -v swift-demangle)" \
            || { echo "error: swift-demangle is not on the PATH" >&2; exit 2; }
        ;;
esac
export SWIFT_DEMANGLE
for tool in swift python3; do
    command -v "$tool" > /dev/null || {
        echo "error: $tool is not installed; in a Claude cloud session, use --docker" >&2; exit 1
    }
done

SCRATCH="$PWD/.build/coverage/$PLATFORM"
LOG="$SCRATCH/test.log"
mkdir -p "$SCRATCH"

echo "Running every test with coverage instrumentation on ${LABEL}…"
# One test at a time: tests that run the same code on several threads at
# once update its counters without atomics, and a lost update can leave a
# line that ran at 0. In parallel, 13 runs in 80 read 99.9% that way, on a
# line every run covers; one at a time, none in 70 did, for about a second
# more (row 67).
swift test --scratch-path "$SCRATCH" ${TRAITS[@]+"${TRAITS[@]}"} ${XUNIT[@]+"${XUNIT[@]}"} --enable-code-coverage --no-parallel > "$LOG" 2>&1 || {
    # The log stays behind on the machine, which in CI is gone with the run:
    # show the lines that say what failed, and how the run ended.
    {
        echo "build or tests failed: see $LOG"
        echo "── what failed:"
        grep -E 'error:|✘|failed|Fatal error' "$LOG" | head -n 60
        echo "── the log's last lines:"
        tail -n 15 "$LOG"
    } >&2
    exit 1
}

# SwiftPM merges the run's profiles and exports them as llvm-cov JSON, beside
# the merged profile.
JSON="$(swift test --scratch-path "$SCRATCH" ${TRAITS[@]+"${TRAITS[@]}"} --show-codecov-path)"
PROFILE="$(dirname "$JSON")/default.profdata"
for input in "$JSON" "$PROFILE"; do
    [ -e "$input" ] || { echo "error: missing coverage input: $input" >&2; exit 1; }
done

# Every Swift source of the package, which the report must account for, and
# the modules whose names --verbose shortens away.
SOURCES=()
while IFS= read -r source; do
    SOURCES+=(--source "$source")
done < <(find "$PWD/Sources" "$PWD/Plugins" -name '*.swift' | sort)
MODULES=()
for directory in Sources/*/ Plugins/*/; do
    name="$(basename "$directory")"
    MODULES+=(--module "${name//-/_}")
done

echo
[ ${#TRAITS[@]} -eq 0 ] || LABEL="$LABEL, without the default traits"
python3 "$REPORT" "$EXCLUSIONS" --label "affected-tests, $LABEL" --root "$PWD" \
    --ignore '/Tests/|/\.build/' --min "$MIN" "${SOURCES[@]}" "${MODULES[@]}" \
    ${EXTRA[@]+"${EXTRA[@]}"} < "$JSON"
STATUS=$?
echo

# llvm-cov writes absolute SF: paths, so the repository's root is cut off
# here. index() compares the path as text, where sed would read it as a
# pattern. The test bundle is a directory on macOS and a file on Linux.
if [ -n "$LCOV" ]; then
    BUNDLE="$(ls -d "$(swift build --scratch-path "$SCRATCH" ${TRAITS[@]+"${TRAITS[@]}"} --show-bin-path)"/*PackageTests.xctest)"
    BINARY="$BUNDLE"
    if [ -d "$BUNDLE" ]; then
        BINARY="$BUNDLE/Contents/MacOS/$(basename "$BUNDLE" .xctest)"
    fi
    {
        echo "TN:$PLATFORM"
        "${LLVM_COV[@]}" export -format=lcov "$BINARY" -instr-profile "$PROFILE" \
            -ignore-filename-regex='/Tests/|/\.build/' \
            | awk -v root="SF:$PWD/" 'index($0, root) == 1 { $0 = "SF:" substr($0, length(root) + 1) } { print }'
    } >&3 || {
        echo "error: llvm-cov could not write LCOV" >&2; exit 1
    }
fi

exit "$STATUS"
