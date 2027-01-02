#!/usr/bin/env python3
"""Write, in Markdown, what the selection of a pull request's tests missed:
the tests selected, against every test the full run ran, and each test that
failed in the full run though the selection left it out. Item 37 of
TODOs-Archive.md.

Usage: ci-selection.py <selected.xml> <full.xml> >> "$GITHUB_STEP_SUMMARY"

Both files are what Swift Testing writes for `swift test --xunit-output`:
`<name>-swift-testing.xml`. The selected one comes from the run of the tests
the tool selected, the full one from the run of every test that measures
coverage. A test is named by its classname, the module and its suites, and its
name, the function's: `AffectedTestsCoreTests.PathsTests/relative()`. Its
time comes from the full run, one test at a time and measuring coverage, so
the share it gives is of that run's time.

A file that is missing means its run didn't happen: an earlier step failed,
or the change touched only documentation and nothing was built. The report
then says so. Exit status: 0, whatever it found, since a failed test already
fails the job; 2 when a file can't be read as the results of a run.
"""

import os
import sys
import xml.etree.ElementTree as ET


def results(path):
    """The tests in the file at path, each with its time and whether it
    failed, or None when there is no file."""
    if not os.path.exists(path):
        return None
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as error:
        print(f"ci-selection: {path} is not XML: {error}", file=sys.stderr)
        sys.exit(2)
    tests = {}
    for case in root.iter("testcase"):
        identifier = f"{case.get('classname', '')}/{case.get('name', '')}"
        failed = case.find("failure") is not None or case.find("error") is not None
        tests[identifier] = (float(case.get("time") or 0), failed)
    return tests


def listed(identifiers):
    return "".join(f"- `{identifier}`\n" for identifier in sorted(identifiers))


def report(selected, full):
    lines = ["## What the selection missed", ""]
    if full is None:
        if selected is None:
            lines.append("Neither run wrote its results: nothing was built, or an earlier step failed.")
        else:
            lines.append("The full run wrote no results, so nothing can be compared: a selected test, or an earlier step, failed.")
        return "\n".join(lines) + "\n"
    if selected is None:
        lines.append("The selected run wrote no results, so nothing can be compared: an earlier step failed.")
        return "\n".join(lines) + "\n"

    total = sum(time for time, _ in full.values())
    chosen = [identifier for identifier in full if identifier in selected]
    share = sum(full[identifier][0] for identifier in chosen)
    summary = f"Selected {len(chosen)} of the {len(full)} tests the full run ran"
    if total > 0:
        summary += (
            f", which took {100 * share / total:.0f}% of its time"
            f" ({share:.1f} s of {total:.1f} s, one test at a time, measuring coverage)"
        )
    lines.append(summary + ".")
    lines.append("")

    failed = [identifier for identifier, (_, failed) in full.items() if failed]
    missed = [identifier for identifier in failed if identifier not in selected]
    passed_before = [identifier for identifier in failed if identifier in selected and not selected[identifier][1]]
    unknown = [identifier for identifier in selected if identifier not in full]
    if not failed:
        lines.append("No test failed in the full run, so the selection missed none.")
    elif not missed:
        lines.append(f"{len(failed)} tests failed in the full run, and the selection ran each of them: it missed none.")
    if missed:
        lines.append(f"**Missed: {len(missed)}.** These failed in the full run, and the selection left them out:")
        lines.append("")
        lines.append(listed(missed).rstrip("\n"))
    if passed_before:
        lines.append("")
        lines.append(
            f"{len(passed_before)} passed in the selected run and failed in the full one, "
            "which runs them one at a time: not a miss, but a test that depends on what runs with it."
        )
        lines.append("")
        lines.append(listed(passed_before).rstrip("\n"))
    if unknown:
        lines.append("")
        lines.append(f"{len(unknown)} ran in the selected run but not in the full one:")
        lines.append("")
        lines.append(listed(unknown).rstrip("\n"))
    return "\n".join(lines) + "\n"


def main(arguments):
    if len(arguments) != 2:
        print(__doc__.split("\n\n")[1], file=sys.stderr)
        return 2
    sys.stdout.write(report(results(arguments[0]), results(arguments[1])))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
