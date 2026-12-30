#!/usr/bin/env python3
"""Check TODOs.md and TODOs-Archive.md against the invariants in WORKFLOW.md.

Usage: Docs/check-rows.py [options]   (Scripts/check-rows.py is a symlink to it)

  --base REF   the ref this branch is measured against, used to find the rows
               the branch closed (default: main). A ref that cannot be
               resolved is a usage error: without it, `complete` has only HEAD
               to measure against and `preserved` cannot run at all. The one
               exception is a repository with no commits yet, where there is
               nothing to compare against
  -q, --quiet  print nothing unless a check fails
  -h, --help   this text

The script only reads; it never writes. Run it after moving a row into the
archive and before asking to merge, because the move is the moment at which
the invariants break.

Exit status: 0 if every check passed, 1 if any failed, 2 on a usage error.

Why this is a checker, and not a script that edits rows. Both accidents it was
written for were caused by scripts that wrote. One removed a row from TODOs.md
and then stopped at a later check that failed, so the row was in neither file
until the commit was undone. The other overwrote the start of an existing row
while filing a new one, and left the old row's tail attached to the new row;
that was caught only because someone read the line back. So rows are still
edited by hand, and the machine does the part that is mechanical and was being
skipped.

The checks, in the order they run:

  shape      every table row parses: a number, two checkboxes, a non-empty
             description, and a closing " |"; no number appears twice within
             one file; no line holds a second row glued onto the end of the
             first; both files end in exactly one newline; the header row has a
             blank line before it and no blank line stands inside the table,
             either of which stops it rendering as a table.
             In the two-part shape, every table row has exactly one body and
             every body a table row
  unique     no number is in both files at once; the repeats inside one
             file are `shape`'s, above
  complete   the numbers run 1..max with no gaps, no number this branch files
             is filed differently on another branch, and no number has gone
             missing that existed at the merge base, at HEAD, at any commit
             on the branch, or in either parent of a merge. A gap is excused,
             and named in the output, when the number is on the tip of the
             base ref, or on another local branch that filed it after
             diverging from this one: that row arrives when the other side
             merges
  order      the archive is in number order
  handled    archived rows are Handled [x]; open rows are not
  preserved  a row closed on this branch kept the text it had before the
             move, with only its closing note added. Whitespace is normalised
             on both sides, so that a row may be wrapped as it is archived

Below the checks it prints one note, when the base ref holds a commit touching
this file that the branch does not have. That is the case where a row would be
closed under an old checker. It is a note and not a check: the exit status does
not change, and `-q` stays silent.

Either file may be written in one of two shapes, and nothing has to declare
which. In the **one-line shape** a row is a single table row whose last cell
holds the whole text. In the **two-part shape** the table holds short titles
and each row's text lives below it in a `### N.` section, which can be wrapped.
A file is read in the second shape when it has any such section.

The two-part shape exists because of what the one-line shape costs to read.
Measured on this repository's archive (item 22): wrapped, a grep for one word
prints 449 bytes where one line per row prints 18,430; the patch for appending
a closing note is 719 bytes against 24,297; and a conflict over the same row is
183 bytes against 6,193. Two branches closing *different* rows conflict the
same either way, so the case rests on reading rather than on merging.

It has a price, and `preserved` pays it. That check compared the archived text
with the text the row had before the move, character for character. A row that
leaves a one-line TODOs.md and arrives wrapped differs in whitespace alone, so
the comparison now normalises whitespace on both sides. It is therefore blind
to a change that only moves whitespace about, where it used to catch
everything. This is the one check this process leans on hardest, and the
weakening was accepted deliberately rather than overlooked.

A description may legitimately contain "|" inside a code span; in the
repository this was written for, seven rows do. Rows are therefore parsed by
anchoring on the shape of the whole row. Counting separators would report
those rows as malformed.

Two things are deliberately not checked. Both decisions rest on measurement.

First, a row's text is compared only against the commit it was moved from, not
against the base ref. Comparing against the base would also catch a row that
was rewritten earlier on its branch. Across 56 real closures, though, it would
have caught nothing and raised two false alarms: one row whose coverage
figures were removed to obey a standing rule, and one in which "needs the
Maintainer's decision" became the decision. Rows are revised while they are
worked on, and that is the process working as intended.

Second, there is no warning level, only pass and fail, so that the exit code
is the whole answer. This follows from the first decision: without the
comparison against the base, no remaining check has a reason to report
something that a reader would then have to judge.
"""

import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

TODOS = "TODOs.md"
ARCHIVE = "TODOs-Archive.md"

# | 42 | [x] | [ ] | text, which may itself contain "|" |
ROW = re.compile(r"^\| (\d+) \| \[([ x])\] \| \[([ x])\] \| (.*) \|$")
# A body heading in the two-part shape: the table holds short titles and each
# row's text lives below as its own section, so that it can be wrapped. Item 22
# measured why that is worth allowing. Wrapped, a grep for one word prints 449
# bytes where one line per row prints 18,430, a patch for a closing note 719
# against 24,297, and a conflict over the same row 183 against 6,193.
BODY = re.compile(r"^### (\d+)\.")
# A line that is meant to be a row but does not parse. Without this, a mangled
# row would be skipped silently, and no check below would ever see it.
ROWISH = re.compile(r"^\|\s*\d+\s*\|")
# A second row glued onto the end of another row's line. This happens when the
# file has no final newline and a row is appended with `>>`. The last row ends
# in " |", so the new row follows it on the same line: "… || 59 | [ ] | …". The
# line still parses as one row, whose description swallows the second row, so
# every check passes and the appended row is never counted (found in a copy).
#
# The pattern is anchored on that "||". It does not match row-shaped text
# anywhere in a description, because a row may legitimately quote a row: item
# 150 here quotes the very `echo` that caused the problem. Across 575 commits
# in all three repositories, the looser pattern matched only that row, three
# times, and this pattern matched nothing.
GLUED = re.compile(r"\|\s*(\| (\d+) \| \[[ x]\] \| \[[ x]\] \|)")
# The header row of either file's table. The framing check below needs to find
# where the table starts; nothing else cares.
HEADER = re.compile(r"^\|\s*#\s*\|")


class Row:
    def __init__(self, number, picked_up, handled, text, line):
        self.number = number
        self.picked_up = picked_up
        self.handled = handled
        self.text = text
        self.line = line
        self.title = None   # the table's short title, when the body is below
        self.body_line = None  # where that body starts, in the two-part shape


def parse(content, path):
    """Return the rows keyed by number, and the problems found while reading them."""
    rows, problems = {}, []
    for number, line in enumerate(content.split("\n"), 1):
        match = ROW.match(line)
        if not match:
            if ROWISH.match(line):
                problems.append(f"{path}:{number}: does not parse as a row: {line[:70]}…")
            continue
        row = Row(int(match.group(1)), match.group(2) == "x",
                  match.group(3) == "x", match.group(4), number)
        if not row.text.strip():
            problems.append(f"{path}:{number}: row {row.number} has an empty description")
        glued = GLUED.search(row.text)
        if glued:
            problems.append(
                f"{path}:{number}: row {row.number}'s line also holds row {glued.group(2)}, "
                f"glued onto its end — that row is counted by nothing until the line is split")
        if row.number in rows:
            # A dict keyed by number hides a repeat: the second row replaces
            # the first, and every check below then reads one row where the
            # file holds two. `unique` cannot see it either, because it
            # compares the two files with each other and not a file with
            # itself. Found in a repository adopting the process, which also
            # pointed out that the conflict resolution WORKFLOW.md prescribes —
            # keep every row either side filed — is what puts both rows in one
            # file, so following the document defeated the check (item 64).
            problems.append(
                f"{path}:{number}: row {row.number} is in this file twice, first at "
                f"line {rows[row.number].line} — the second hides the first, and every "
                f"check below reads one row where the file holds two")
        rows[row.number] = row

    problems += framing_problems(content, path)

    bodies, found = read_bodies(content, path)
    problems += found
    if bodies:
        for number, row in rows.items():
            if number in bodies:
                row.title, row.text = row.text, bodies[number][0]
                row.body_line = bodies[number][1]
            else:
                problems.append(f"{path}:{row.line}: row {number} has no body below the table")
        for number, (_, line) in bodies.items():
            if number not in rows:
                problems.append(f"{path}:{line}: the body for row {number} has no row in the table")
    return rows, problems


def framing_problems(content, path):
    """Problems with the lines around the table rather than with the rows.

    A Markdown table needs a blank line before it, and a blank line inside it
    ends it: the rows below that blank render as text. Neither condition
    changes how this script reads the file, which is why it went unnoticed —
    a copy's closing script collapsed repeated blank lines, took the blank out
    from in front of the header and left two at the end, and the table stopped
    rendering while every check passed, through three merges (item 67, found in
    a copy and caught there by eye).

    The scan stops at the first line after the table that is neither a row nor
    blank. In the two-part shape that is `## The rows`, so the bodies below —
    which may quote a row line — are never read as part of the table.
    """
    lines = content.split("\n")
    header = next((i for i, line in enumerate(lines) if HEADER.match(line)), None)
    if header is None:
        return []
    problems = []
    if header > 0 and lines[header - 1].strip():
        problems.append(f"{path}:{header + 1}: the header row needs a blank line before it, "
                        f"or the table does not render as a table")
    i = header + 2
    while i < len(lines) and (ROW.match(lines[i]) or ROWISH.match(lines[i])):
        i += 1
    if i < len(lines) and not lines[i].strip():
        j = i
        while j < len(lines) and not lines[j].strip():
            j += 1
        if j < len(lines) and (ROW.match(lines[j]) or ROWISH.match(lines[j])):
            problems.append(f"{path}:{i + 1}: a blank line here ends the table, so every row "
                            f"below it renders outside it")
    if content.endswith("\n\n"):
        problems.append(f"{path}: the file ends with a blank line, so a row appended to it "
                        f"lands below the table rather than in it")
    return problems


def read_bodies(content, path):
    """The `### N.` sections of a file in the two-part shape, by number.

    A file is in that shape when it has any such section, and in the one-line
    shape when it has none, so nothing has to be declared anywhere. Returns
    each body's text and the line it starts on, together with the problems that
    can be seen from here. A number with two bodies is one of those; a body
    without a table row, or a row without a body, is reported by the caller,
    which is the part that knows the table.
    """
    bodies, problems = {}, []
    number, start, collected = None, 0, []

    def finish():
        if number is not None:
            bodies[number] = ("\n".join(collected).strip(), start)

    for line_number, line in enumerate(content.split("\n"), 1):
        heading = BODY.match(line)
        if heading:
            finish()
            number, start, collected = int(heading.group(1)), line_number, []
            if number in bodies:
                problems.append(f"{path}:{line_number}: row {number} has more than one body")
            continue
        if line.startswith("#"):
            finish()
            number, collected = None, []
            continue
        if number is not None:
            collected.append(line)
    finish()
    return bodies, problems


_ANSWERS = {}


def git(*args):
    """Return git's stdout, or None if the command failed.

    The answer is kept for the rest of the run. Every command this script
    gives git reads something — show, rev-parse, merge-base, rev-list,
    for-each-ref — and the repository does not change while the checker runs,
    so the same question has the same answer, and asking twice costs a process
    and buys nothing. It was asked twice a great deal: with branches cut from
    one main they share a merge base, and the row files there were read once
    per branch.
    """
    if args in _ANSWERS:
        return _ANSWERS[args]
    done = subprocess.run(["git", *args], capture_output=True, text=True)
    _ANSWERS[args] = done.stdout if done.returncode == 0 else None
    return _ANSWERS[args]


def prefetch(revs):
    """Read both row files at many revisions in one git process.

    `git cat-file --batch` answers a list of `rev:path` questions down one
    pipe, where `git show` costs a process each. The answers go into the cache
    `git` uses, under the key `git("show", f"{rev}:{path}")` would make, so no
    caller changes and anything this misses falls through to `show` as before.
    """
    wanted = [(rev, path) for rev in revs for path in (TODOS, ARCHIVE)
              if ("show", f"{rev}:{path}") not in _ANSWERS]
    if not wanted:
        return
    query = "".join(f"{rev}:{path}\n" for rev, path in wanted)
    done = subprocess.run(["git", "cat-file", "--batch"], input=query.encode(),
                          capture_output=True)
    if done.returncode != 0:
        return
    out, at = done.stdout, 0
    for rev, path in wanted:
        end = out.find(b"\n", at)
        if end < 0:
            return
        header, at = out[at:end], end + 1
        fields = header.split()
        if len(fields) == 3 and fields[1] == b"blob":
            size = int(fields[2])
            body, at = out[at:at + size], at + size + 1
            _ANSWERS[("show", f"{rev}:{path}")] = body.decode("utf-8", "replace")
        else:
            _ANSWERS[("show", f"{rev}:{path}")] = None


def check_unique(todos, archive):
    return [f"row {n} is in both TODOs.md (line {todos[n].line}) and "
            f"TODOs-Archive.md (line {archive[n].line})"
            for n in sorted(set(todos) & set(archive))]


def numbers_at(commit):
    """Return every row number in both files at a commit, or None if neither file can be read."""
    found = set()
    seen_a_file = False
    for path in (TODOS, ARCHIVE):
        content = git("show", f"{commit}:{path}")
        if content is None:
            continue
        seen_a_file = True
        rows, _ = parse(content, path)
        found |= set(rows)
    return found if seen_a_file else None


def reference_points(base):
    """Return the commits whose rows must all still be present, with a name for each.

    Contiguity alone cannot detect the loss of the *highest* row, because
    1..n-1 is still contiguous. That is also the row most likely to be lost,
    since the row being closed is usually the newest one. The upper bound
    therefore has to come from outside the files being checked. Four kinds of
    reference point provide it:

    - the base ref, which catches a row dropped on this branch;
    - both parents of HEAD, when HEAD is a merge. They catch a merge
      resolution that drops a row filed on main while the branch was open,
      which is the case WORKFLOW.md warns about;
    - HEAD itself, which catches a row that was deleted but not yet committed;
    - **every commit on the branch**, because a row can be filed on a branch
      and lost on the same branch, and no other reference point contains such
      a row.

    The last kind is not a corner case. Step 6 of WORKFLOW.md turns a kept
    inbox entry into the newest row on the branch, immediately before the
    hand edits that step 7 makes to these two files. The row a branch is most
    likely to lose is therefore exactly the row the base ref has never seen.

    Sweeping one repository's whole history found no loss: all 455 commits
    were compared against their own parents, and none had lost a row. The one
    real instance so far came from another repository, where a script that
    edited rows left a row in neither file.

    Each reference point is read with one `git show` per file, so the cost is
    two reads per commit on the branch. Points are deduplicated by SHA. On
    main, `base..HEAD` is empty, so a check there costs what it did before
    branch commits were added.
    """
    points, seen = [], set()

    def add(name, revision, kind):
        sha = (git("rev-parse", "--verify", "--quiet", revision) or "").strip()
        if sha and sha not in seen:
            seen.add(sha)
            points.append((name, sha, kind))

    # Use the *merge base*, not the tip of `base`. WORKFLOW.md expects rows to
    # be filed on main while a branch is open. Measuring against main's tip
    # reported such a row as lost by the branch, although it is the one row a
    # branch is entitled not to have. The tip is still checked after the
    # merge, as HEAD^1. (Measuring against the tip was the first attempt, and
    # it was wrong.)
    tip = (git("rev-parse", "--verify", "--quiet", base) or "").strip()
    fork = (git("merge-base", base, "HEAD") or "").strip()
    if fork:
        add(base if fork == tip else f"the {base} merge base", fork, "ref")
    elif tip:
        add(base, tip, "ref")
    add("HEAD", "HEAD", "head")
    parents = (git("rev-list", "--parents", "-n", "1", "HEAD") or "").split()[1:]
    if len(parents) > 1:
        for i, parent in enumerate(parents, 1):
            add(f"HEAD^{i}", parent, "parent")
    for commit in (git("rev-list", f"{base}..HEAD") or "").split():
        add(commit[:7], commit, "branch")
    return points


def branch_names():
    """Every branch this repository can see that is not merged into HEAD.

    A branch merged into HEAD cannot make any of the three checks that use this
    list say anything, so asking git about it is paid for and discarded. Its
    merge base with HEAD is its own tip, and all three read the merge base:
    `collisions_elsewhere` passes over a number the fork already holds, which
    is then every number on the branch; `claimed_elsewhere` compares a box
    against the same box; and `filed_on_another_branch` wants a number the tip
    holds and the fork does not, which cannot exist when they are one commit.
    Skipping those branches therefore removes work and not cover.

    It removes most of the work, because most branches in a worked repository
    are merged. Measured in a copy on 2026-12-30, where the checker runs before
    every commit: of some 340 local and remote branches only 18 were unmerged,
    and the run went from 705 git processes and 9.1 s to 46 and 0.6 s. Measured
    in a fixture of 80 merged branches the same day: 257 git processes and
    3.23 s to 18 and 0.29 s, with identical output. The cost this leaves is one
    `merge-base` per unmerged branch, plus the batched read of the row files at
    each distinct fork, which item 118 left deliberately and which no longer
    dominates once the merged branches are gone (item 119).

    **The filter is dropped when HEAD does not resolve**, which is the one state
    where it would cost cover rather than work. With an unborn HEAD and branches
    already present — `git checkout --orphan` in a repository that has them —
    `for-each-ref --no-merged=HEAD` fails outright, exit 128, and `git` reports
    a failure as None, so the list would come back empty and all three checks
    would fall silent with real branches sitting there holding rows. Measured on
    2026-12-30: in that state the collision on a sibling branch is reported
    today, and with an unguarded filter it is not. A repository with no commits
    at all also fails that command, and there the empty answer is correct, since
    it has no branches either; the guard covers both by asking git for the list
    it can answer.

    Remote-tracking refs are included because a row is held on a branch, and a
    branch may live in another clone. Until a repository had a remote this read
    `refs/heads` alone, and the first one to gain an origin would have had
    correct work fail: a branch that skipped a number another clone holds was
    reported as having lost it (measured for item 35). What a remote-tracking
    ref cannot do is refresh itself, so everything decided here is only as
    fresh as the last fetch.

    `origin/HEAD` is dropped. Its short name is the remote's own name, so it
    would be offered as the branch a row is arriving on, which is not a branch
    anybody can merge.
    """
    unmerged = ["--no-merged=HEAD"] if git("rev-parse", "--verify", "--quiet",
                                           "HEAD") else []
    names = []
    for line in (git("for-each-ref", "--format=%(refname)%09%(refname:short)",
                     *unmerged, "refs/heads", "refs/remotes") or "").splitlines():
        full, _, short = line.partition("\t")
        if short and not full.endswith("/HEAD"):
            names.append(short)
    prefetch(names)
    return names


def filed_on_another_branch(n, heads):
    """Return the local branch that filed row `n` after diverging from HEAD, or None.

    A branch counts only if it holds the number *and its merge base with HEAD
    does not*. Holding the number is not enough. An older branch still holds
    every row that existed when it was cut, so excusing any number that some
    branch holds hid a real loss: with such a branch open, a row deleted on
    main, committed or not, passed as "arriving" (measured for item 148).

    A number that is absent from the merge base was filed on the other branch
    after the two diverged. This line of history never had the row, so it
    cannot have lost it. The same reasoning makes the merge base a reference
    point for `base`.
    """
    for name in heads:
        held = heads[name]
        if held is None:
            held = heads[name] = (numbers_at(name) or set(),
                                  (git("merge-base", name, "HEAD") or "").strip())
        numbers, fork = held
        if n in numbers and fork and n not in (numbers_at(fork) or set()):
            return name
    return None


def collisions_elsewhere(todos):
    """Numbers this branch files that another branch files with different text.

    The numbering rule says to look at main and at every open branch before
    choosing, and a session that looked only at main filed a number another
    session was filing at that moment. Nothing reported it: the checker was
    clean on both branches, and it surfaced when a worktree directory name
    collided (item 68, found in a copy).

    Two cases must stay silent, and they are why the text is compared at all.
    The same number with the same text is one row seen twice, which is what a
    take looks like while one branch holds a row it took from another. A number
    both branches inherited from their merge base is not a collision either: it
    was filed once, before they diverged. A check that fired on either would be
    one people learn to skip, which is worse than the silence it replaces.
    """
    here = (git("rev-parse", "--abbrev-ref", "HEAD") or "").strip()
    problems = []
    for name in branch_names():
        if name == here:
            continue
        content = git("show", f"{name}:{TODOS}")
        if content is None:
            continue
        theirs, _ = parse(content, TODOS)
        fork = (git("merge-base", name, "HEAD") or "").strip()
        inherited = (numbers_at(fork) or set()) if fork else set()
        for number in sorted(todos):
            other = theirs.get(number)
            if other is None or number in inherited:
                continue
            if _flat(other.text) != _flat(todos[number].text):
                problems.append(
                    f"row {number} is also filed on {name}, with different text — "
                    f"one of the two branches has to take another number")
    return problems


def claimed_elsewhere(todos):
    """Rows this branch picked up that another branch picked up too.

    `complete` reports a number *filed* on two branches and is blind to one
    *picked up* on two, because `filed_on_another_branch` counts a branch only
    if the number is absent from its merge base — which is exactly a row that
    came from main, and every row being picked up came from main. That guard is
    right for what it was written for (item 148), and it is why this needed a
    check of its own rather than a loosened one.

    Measured in item 84's spike: two agents ticked `Picked up` on the same row
    on their own branches and the checker exited 0 on both, before either
    merged. Nothing else catches it either. Git's one-worktree-per-branch
    guarantee keys on the branch name, so two short names make two branches,
    and the worktree directory collides only if the path is keyed on the number
    (item 85). The copy with the most sessions picking up rows in parallel had
    no worktree lock at all until that item.

    What is compared is the *transition*, not the value: the box must be `[x]`
    here and `[x]` there while the merge base has `[ ]`. Comparing the value
    would report every branch that was open while an item was worked, which is
    a check people learn to skip. A number the other branch does not hold at
    the merge base is a filing collision and belongs to `complete`, so it is
    left alone here.

    One case it cannot see, found while writing its own fixture. If two agents
    make byte-identical pick-up commits — same parent, tree, message and
    second — git writes one commit object and both branches point at it. The
    merge base is then that commit, the box is already `[x]` there, and no
    transition exists to find, even after the two diverge later. The commit
    message convention makes this unlikely, since `FEAT-00077: pick up …`
    carries a description that two sessions would word differently, and a
    second's difference in timestamp is enough on its own. It is recorded
    because it is a real hole rather than a fixture quirk, and because the
    fixture had to be changed to avoid it.
    """
    here = (git("rev-parse", "--abbrev-ref", "HEAD") or "").strip()
    mine = [n for n, row in todos.items() if row.picked_up]
    if not mine:
        return []
    problems = []
    for name in branch_names():
        if name == here:
            continue
        content = git("show", f"{name}:{TODOS}")
        if content is None:
            continue
        theirs, _ = parse(content, TODOS)
        fork = (git("merge-base", name, "HEAD") or "").strip()
        if not fork:
            continue
        at_fork_text = git("show", f"{fork}:{TODOS}")
        if at_fork_text is None:
            continue
        at_fork, _ = parse(at_fork_text, TODOS)
        for number in sorted(mine):
            other, before = theirs.get(number), at_fork.get(number)
            if other is None or before is None:
                continue
            if other.picked_up and not before.picked_up:
                problems.append(
                    f"row {number} is picked up here and on {name}, and was not "
                    f"picked up at the merge base — two branches have claimed it")
    return problems


def check_complete(numbers, base):
    # Having no rows at all is a legitimate state: it is what a repository
    # looks like after it has copied the templates and deleted their example
    # rows. This used to be reported as "no rows found at all", so the first
    # thing a new copy of this workflow did was fail. Staying silent here does
    # not hide a mangled file that parses to nothing: `shape` reports any line
    # that is meant to be a row and does not parse, and the reference points
    # below catch rows that have gone missing.
    #
    # A number that is missing from these files but present on the tip of
    # `base` is not a gap. It is a row that was filed on main while this
    # branch was open, and it arrives at the merge. WORKFLOW.md tells the
    # branch to skip a number that main has taken, and that skip is what
    # leaves the hole. Excusing the hole cannot hide a real loss. A row that
    # existed at the merge base and was deleted on this branch is still
    # caught, by the merge base, HEAD and the branch's own commits below. A
    # row filed on main after the fork is one this branch never had, so the
    # branch cannot have lost it.
    #
    # The same hole appears when the number was filed on *another open
    # branch*, because WORKFLOW.md tells a branch to skip that number too.
    # Until item 148, every choice failed: taking the number collided at the
    # merge, and skipping it failed here, both on the branch and on main after
    # it merged, until the other branch landed (found in a copy). Only
    # local branches are read: worktrees share them, and nothing in this
    # process pushes. They are read only when `base` does not explain a gap,
    # at two reads per branch.
    elsewhere = numbers_at(base) or set() if numbers else set()
    heads = None

    problems, arriving, on_branches = [], [], {}
    if numbers:
        for n in sorted(set(range(1, max(numbers) + 1)) - numbers):
            if n in elsewhere:
                arriving.append(n)
                continue
            if heads is None:
                heads = dict.fromkeys(branch_names())
            branch = filed_on_another_branch(n, heads)
            if branch:
                on_branches.setdefault(branch, []).append(n)
            else:
                problems.append(f"row {n} is in neither file — it was lost, not closed")

    named, branch_commits = [], 0
    for name, commit, kind in reference_points(base):
        was = numbers_at(commit)
        if was is None:
            continue
        if kind == "branch":
            branch_commits += 1
        else:
            named.append(name)
        problems += [f"row {n} was in {name} and is now in neither file"
                     for n in sorted(was - numbers)]

    # Named points are listed individually. Branch commits are only counted,
    # so that the line stays readable on a branch of any length.
    checked = list(named)
    if branch_commits:
        checked.append(f"{branch_commits} commit{'s' if branch_commits > 1 else ''} on the branch")

    note = "no gaps in the numbering" if numbers else "no rows yet"
    if arriving or on_branches:
        # Excused gaps are reported, not passed over in silence. The reader
        # should see which numbers are being excused and why. For a number on
        # another branch the branch is named as well, because the gap stays
        # excused only while that branch exists.
        def rows(ns):
            return (f"row{'s' if len(ns) > 1 else ''} {', '.join(str(n) for n in ns)} "
                    f"{'are' if len(ns) > 1 else 'is'}")
        parts = [f"{rows(arriving)} on {base}, arriving at the merge"] if arriving else []
        parts += [f"{rows(ns)} on {name}, arriving when it merges"
                  for name, ns in on_branches.items()]
        note = "; ".join(parts) + "; no other gaps"
    note += f"; nothing lost against {', '.join(checked)}" if checked else " (no ref to compare against)"
    return problems, note


def checker_changed_on(base):
    """A note when `base` holds a commit, touching this file, that HEAD lacks.

    Not a check: it returns a line to print and never changes the exit status,
    which stays the whole answer. WORKFLOW.md asks an agent to look at what
    changed on main before merging, and that step is skipped — by a session in
    a copy, which reported it, and by this one. A note cannot be skipped,
    because the checker is run before every merge anyway.

    It is deliberately narrow. "main has moved" is nearly always true where
    several agents work, so it would become a line people read past, which is
    the warning level this script refuses to have. A commit touching the
    checker itself is rare, and it is the case the staleness rule exists for: a
    row closed under an old checker, by a branch cut before the new one landed.

    The path is worked out rather than written down. resolve() first, because a
    copy reaches this file through a symlink and only the resolved path is what
    git records changes against; then relative to the repository git reports,
    so that no file name is fixed here and moving this file keeps the note
    working.
    """
    top = (git("rev-parse", "--show-toplevel") or "").strip()
    if not top:
        return None
    try:
        relative = Path(__file__).resolve().relative_to(Path(top))
    except ValueError:
        return None
    count = (git("rev-list", "--count", f"HEAD..{base}", "--", str(relative)) or "").strip()
    if not count or count == "0":
        return None
    commits = "commit" if count == "1" else "commits"
    return (f"{count} {commits} on {base} that this branch does not have "
            f"touched {relative}; re-read it before closing a row")


def check_order(archive):
    """Check that both halves of the archive are in number order.

    In the two-part shape a row is a table line and a `### N.` body, and
    `AGENTS.md` says closing a row writes both of them in number order. This
    check read only the table for as long as the shape existed, because
    `parse` kept the table's line on the row and dropped the body's, so the
    sort below compared table lines with table lines. A table in order whose
    bodies were in some other order passed silently.

    It was found by doing it (item 77): this repository's own bodies ran 72,
    73, 75, 76, 74, because each closing body was appended to the end of the
    file — correct while rows close in ascending order, wrong the first time
    one does not. Item 74 was filed before 75 and 76 and closed after both,
    having been held deliberately for company, and a held row is exactly the
    case an append-at-the-end habit gets wrong. Item 73 made held rows normal.

    Both halves are reported, so that putting one right does not hide the
    other.
    """
    def disordered(line_of, describe):
        rows = [row for row in archive.values() if line_of(row) is not None]
        in_file = sorted(rows, key=line_of)
        by_number = {row.number: row for row in rows}
        return [describe(by_number[b], a)
                for a, b in zip((r.number for r in in_file), (r.number for r in in_file[1:]))
                if b < a]

    problems = disordered(
        lambda row: row.line,
        lambda row, after: f"TODOs-Archive.md:{row.line}: row {row.number} comes after row {after}")
    problems += disordered(
        lambda row: row.body_line,
        lambda row, after: f"TODOs-Archive.md:{row.body_line}: row {row.number}'s body comes "
                           f"after row {after}'s — the table is one half of the two-part "
                           f"shape and the bodies are the other, and both are written in "
                           f"number order")
    return problems


def check_handled(todos, archive):
    problems = [f"TODOs-Archive.md:{row.line}: row {row.number} is archived but not Handled [x]"
                for row in sorted(archive.values(), key=lambda r: r.number)
                if not row.handled]
    problems += [f"TODOs.md:{row.line}: row {row.number} is Handled [x] but still open — "
                 f"a handled row belongs in the archive"
                 for row in sorted(todos.values(), key=lambda r: r.number)
                 if row.handled]
    return problems


def check_preserved(archive, base):
    """Check that rows archived on this branch kept the text they had before the move.

    The text is compared against the last commit in which the row was still in
    TODOs.md, not against the base. WORKFLOW.md asks for what was learned to
    be written into the row while the work is being done, so a row
    legitimately grows on its branch. What must not happen is that the move
    itself changes the text.
    """
    if git("rev-parse", "--verify", "--quiet", base) is None:
        return [], f"skipped: no ref named {base}"

    at_base = git("show", f"{base}:{ARCHIVE}")
    if at_base is None:
        return [], f"skipped: {base} has no {ARCHIVE}"
    archived_at_base, _ = parse(at_base, ARCHIVE)

    closed_here = sorted(set(archive) - set(archived_at_base))
    if not closed_here:
        return [], f"no rows closed since {base}"

    # The commits are listed newest first, so the first one that holds the row
    # is the commit just before the move.
    #
    # `--full-history` is essential. When given a pathspec, git simplifies
    # history by default: at a merge whose tree matches one parent for that
    # path, it follows only that parent. A branch that both files a row and
    # closes it leaves TODOs.md exactly as the first parent had it. The merge
    # is then TREESAME, the branch's own commits are never listed, and the
    # row's text before the move cannot be found. Without the flag, this check
    # reported such a row as "filed closed" and passed, even on a merge whose
    # archived text had been rewritten wholesale. A pass that reads like a
    # fact is worse than the gap it hides. The flag only adds commits to the
    # search, and the loop below still takes the newest one that holds the
    # row.
    commits = (git("rev-list", "--full-history", f"{base}..HEAD", "--", TODOS) or "").split()
    commits.append(base)

    problems, checked, unseen = [], [], []
    for number in closed_here:
        before = None
        for commit in commits:
            content = git("show", f"{commit}:{TODOS}")
            if content is None:
                continue
            rows, _ = parse(content, TODOS)
            if number in rows:
                before = rows[number]
                break
        if before is None:
            unseen.append(number)
            continue
        checked.append(number)
        # Whitespace is normalised on both sides, because a row may leave a
        # one-line TODOs.md and arrive in an archive whose bodies are wrapped.
        # That is the cost of allowing the two-part shape, and it is a real
        # one: this comparison was character-exact and is now blind to a change
        # that only moves whitespace about (item 24).
        was, now = _flat(before.text), _flat(archive[number].text)
        if not now.startswith(was):
            shared = len(_common_prefix(now, was))
            problems.append(
                f"row {number}'s text changed in the move, from character {shared}: "
                f"was …{was[shared:shared + 60]!r}, "
                f"now …{now[shared:shared + 60]!r}")
    note = f"{len(checked)} row(s) closed since {base} kept their text"
    if unseen:
        note += f"; {', '.join(str(n) for n in unseen)} never appeared in {TODOS} (filed closed)"
    return problems, note


def _flat(text):
    """The text with every run of whitespace reduced to one space."""
    return " ".join(text.split())


def _common_prefix(a, b):
    out = []
    for x, y in zip(a, b):
        if x != y:
            break
        out.append(x)
    return "".join(out)


def main():
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("--base", default="main")
    parser.add_argument("-q", "--quiet", action="store_true")
    parser.add_argument("-h", "--help", action="store_true")
    options = parser.parse_args()
    if options.help:
        print(__doc__.strip())
        return 0

    # Run from the repository root, whatever the caller's directory is, the
    # way Scripts/test.sh does, so that the git queries below see the whole
    # tree. resolve() comes first, so that a symlink to this file resolves to
    # this file. That matters in a copy, which reaches this file through
    # Scripts/check-rows.py, a symlink to ../Docs/check-rows.py; only the
    # resolved path is the file git records changes against.
    #
    # Resolving can also land in a different repository, when a copy links
    # straight to the source instead of taking a copy of it. The tree this then
    # changed into was that other repository's, and the run answered about its
    # rows. Measured for item 23: a repository with two open rows was reported
    # as "7 open, 15 archived", which was the other repository's backlog, with
    # every check ok and exit status 0. The caller is told that its own rows
    # passed when its own rows were never read. Nothing here can tell which
    # repository was meant, so it refuses, as item 6 settled for a base ref
    # that cannot be resolved. A caller who is in no repository at all is not
    # refused, because running this by absolute path from anywhere is what the
    # paragraph above promises.
    here = Path(__file__).resolve().parent
    mine = (git("-C", str(here), "rev-parse", "--show-toplevel") or "").strip()
    caller = (git("rev-parse", "--show-toplevel") or "").strip()
    if mine and caller and Path(mine) != Path(caller):
        print("error: this checker belongs to another repository", file=sys.stderr)
        print(f"it is {Path(__file__).resolve()}, in {mine},", file=sys.stderr)
        print(f"and you are in {caller}.", file=sys.stderr)
        print("Take a copy of the checker into this repository, as WORKFLOW.md "
              "describes, and run that one.", file=sys.stderr)
        return 2
    os.chdir(here.parent)

    # A base ref that cannot be resolved is a usage error, not a passed
    # check. The default of `main`, in a repository whose trunk has another
    # name, left `preserved` skipped and `complete` with only HEAD to measure
    # against. A row deleted *and committed* on a branch then passed with exit
    # 0 and six ok lines (item 6, measured in a trunk-only repository). The
    # exit code is meant to be the whole answer, and in that case it was not.
    #
    # The exception is a repository with no commits. It has no trunk to name
    # and nothing to compare against, and a fresh copy of this process must
    # not fail on its first day, which it once did (cd1cb5e). Whether HEAD
    # exists is therefore what separates "cannot do what you asked" from
    # "nothing to do yet".
    if (git("rev-parse", "--verify", "--quiet", "HEAD")
            and git("rev-parse", "--verify", "--quiet", options.base) is None):
        print(f"error: no ref named {options.base}", file=sys.stderr)
        print("--base names the ref this branch is measured against, and two checks "
              "cannot run without it.", file=sys.stderr)
        # The hint lists refs that exist; it does not give an example. It
        # used to be the fixed text "e.g. --base trunk". In a repository whose
        # trunk is `master`, the first run therefore suggested a ref that did
        # not exist, and following the advice produced the identical error
        # again (item 7, found in a copy). When there is nothing to list,
        # as with a detached HEAD whose last branch is gone, nothing is
        # printed, because a hint that guesses is worse than none.
        #
        # Remote-tracking refs are listed as well as local ones. A clone whose
        # HEAD is a feature branch has no local `main` at all; its trunk is
        # only `origin/main`. An ordinary clone or CI checkout can therefore
        # run into this refusal, and a hint that named only local branches
        # would not help it (found in a copy). Falling back to
        # `origin/<name>` automatically is deliberately not done, because a
        # quiet substitution is exactly what this refusal exists to remove.
        #
        # `*/HEAD` is dropped as noise, since it is a symbolic ref to one of
        # the others. Refs are matched on the full name and shown by the short
        # name, because `refs/remotes/origin/HEAD` shortens to plain `origin`.
        # Filtering on the short form left `origin` in the list, where it
        # reads like a branch.
        refs = []
        for line in (git("for-each-ref", "--format=%(refname)%09%(refname:short)",
                         "refs/heads", "refs/remotes") or "").splitlines():
            full, _, short = line.partition("\t")
            if short and not full.endswith("/HEAD"):
                refs.append(short)
        if refs:
            shown = ", ".join(refs[:5])
            if len(refs) > 5:
                shown += f", … ({len(refs)} in all)"
            print(f"This repository's branches: {shown}", file=sys.stderr)
        return 2

    try:
        todos_text = open(TODOS).read()
        archive_text = open(ARCHIVE).read()
    except OSError as error:
        print(f"error: {error}", file=sys.stderr)
        print(f"expected {TODOS} and {ARCHIVE} in the repository root, {Path.cwd()}", file=sys.stderr)
        return 2

    todos, shape = parse(todos_text, TODOS)
    archive, archive_shape = parse(archive_text, ARCHIVE)
    shape += archive_shape
    # Report the condition that glues rows together before it does any harm.
    # A row appended with `>>` to a file whose last line has no newline lands
    # on the end of that line. The condition is cheap to detect, and the fix
    # is one character.
    shape += [f"{path}: no final newline, so the next row appended to it is glued "
              f"onto the last row's line" for path, text in
              ((TODOS, todos_text), (ARCHIVE, archive_text)) if text and not text.endswith("\n")]

    preserved, preserved_note = check_preserved(archive, options.base)
    complete, complete_note = check_complete(set(todos) | set(archive), options.base)
    complete += collisions_elsewhere(todos)
    checks = [
        ("shape", shape, f"{len(todos)} open, {len(archive)} archived"),
        ("unique", check_unique(todos, archive), "no number in both files"),
        ("complete", complete, complete_note),
        ("order", check_order(archive), "archive in number order"),
        ("claimed", claimed_elsewhere(todos), "no row picked up on two branches"),
        ("handled", check_handled(todos, archive), "checkboxes agree with the file"),
        ("preserved", preserved, preserved_note),
    ]

    failed = sum(1 for _, problems, _ in checks if problems)
    moved = checker_changed_on(options.base)
    if failed or not options.quiet:
        print("── Rows (TODOs.md, TODOs-Archive.md) ───────────────────")
        for name, problems, note in checks:
            print(f"  {'FAIL' if problems else 'ok  '}  {name:<10} {'' if problems else note}")
            for problem in problems:
                print(f"          {problem}")
        if moved:
            print(f"  note  {'checker':<10} {moved}")
        print("── %s ─────────────────────────────" %
              ("a check failed" if failed else "every check passed"))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
