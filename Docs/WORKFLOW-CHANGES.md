# Changes to the process

What changed in [WORKFLOW.md](../WORKFLOW.md), the templates in this folder and
`check-rows.py`, newest first, with why. **A copy reads this to see what it is
behind**, and takes the files whole rather than porting an entry by hand.

Each entry names the merge in the repository that owns the canonical copy. That
is **Workflow** (`~/Development/Workflow`) from 2026-09-17; every hash in an
entry below the move is a merge in the repository that hosted the process until
then, which is where that work happened. Entries are added by the change itself,
on its own branch, so a merge carries the record with the work.

Most of these came from a repository *using* the process rather than from the
one hosting it; the finder is named where that is so.

---

## 2026-12-30

**Branches already merged are not consulted** — `Docs/check-rows.py` (item 119,
found by another copy, which found item 118 as well). Item 118 made the checker
read the row files at every ref in one `git cat-file --batch`. It left one
`merge-base` per branch, and with it the read of the row files *at* each merge
base, which the batch never sees because a merge base is not known until
`merge-base` has answered. In the copy that reported this, the remainder was 705
git processes and 9.1 seconds, nearly all of them 340 `merge-base` and 354
`show`, in a repository whose quick check runs the checker before every commit.

**Item 118 was measured on the shape that hides this.** Every fixture it used
cut its branches from one main, so all of them shared a single merge base and
those reads collapsed to one cached pair; its own docstring says as much. A
repository whose branches were cut across a long history is the ordinary case,
and there the per-branch cost survived the fix. The figures in the entry below
are correct for the repositories they were measured in, and they understate the
cost elsewhere.

**The change is one word.** `branch_names` passes `--no-merged=HEAD`, so a
branch already merged into HEAD is never listed. None of the three checks that
read the list can report anything for such a branch: its merge base with HEAD is
its own tip, and `collisions_elsewhere` passes over a number the fork already
holds, `claimed_elsewhere` compares a box against the same box, and
`filed_on_another_branch` wants a number the tip holds and the fork does not,
which cannot exist when the two are one commit. Of some 340 branches in that
copy only 18 were unmerged, and its run went to 46 processes and 0.6 seconds.
Measured here on a fixture of 80 merged branches: 257 processes and 3.23 s to 18
and 0.29 s, with output identical byte for byte and the same exit status.

**The filter is dropped when HEAD does not resolve**, which is the one state
where it would cost cover rather than work. With an unborn HEAD and branches
already present, which is `git checkout --orphan` in a repository that has them,
that command fails outright, exit 128, and `git()` reports a failure as None, so
the list would come back empty and all three checks would fall silent with real
branches sitting there holding rows. Measured: in that state the collision on a
sibling branch is reported today, and with an unguarded filter it is not.

Three cases were added to the source's suite, all of them pass, and they were
shown to fail: removing the guard makes the unborn-HEAD case report WRONG, and
inverting the filter to list the merged branches instead makes 21 assertions
report WRONG. What no case pins is the saving itself, which is a count of
processes rather than an answer, and that is the same limit item 118's cases
have. One `merge-base` per *unmerged* branch remains, which is what item 118
left alone deliberately and which no longer dominates. **Copies must take
`Docs/check-rows.py`.**

---

## 2026-12-26

**The checker no longer starts a git process per ref** — `Docs/check-rows.py`
(item 118, found by another copy, the seventh adopter, a fortnight after
adopting). It started 1,333 processes in a repository with 250 refs and spent
15.5 of 15.8 seconds in them, where parsing the rows took 0.2. Reproduced at the
source before anything changed: 1 ref 0.51 s, 45 refs 2.14 s, 252 refs 16.21 s,
so 40 to 60 ms per ref and all of it process start.

**This is why a copy found it and the source could not.** This repository has
one ref, and so do four of the six older copies; a fifth has five and the sixth
forty-five. The checker has been fast everywhere it was ever run.

Two changes, neither of which alters an answer. `git()` keeps each answer for
the run — all five subcommands it uses read, and the repository does not change
while the checker runs, so the same question has the same answer. And the row
files at every ref are read with one `git cat-file --batch` instead of one
`show` each, stored under the key `show` would have made, so no call site
changes and anything the batch misses falls through to `show` as before.
Measured in synthetic repositories here: 1 ref 0.51 to 0.37 s, 64 refs with real
divergence 5.48 to 1.10 s, 141 refs 6.83 to 1.90 s, 252 refs 11.97 to 3.20 s —
between 1.4 and 5 times faster, slower nowhere, and on a 64-ref repository
holding a real collision and a real double pick-up the two checkers printed
byte-identical output and both exited 1. One `merge-base` per branch remains and
was left alone: removing it means computing merge bases from the commit graph in
Python, which is not worth doing inside the file that protects every backlog.

**Run the new checker against your own rows in a scratch clone before you take
it**, as this document already invites. Two cases were added to the source's
suite and all of them pass, and the cases were shown to fail on planted faults —
but two of three plants changed no answer at all, and the row says which and
why. The copy that found this is the only one where the cost is visible, so its
clone run is worth more than anyone else's. **Copies must take
`Docs/check-rows.py`.**

---

## 2026-11-03

**An approval names the commit it was given at** — `WORKFLOW.md` (item 115,
observed by another copy). The rule said to write into the row who approved it and
when. An approval without a commit has that rule's own defect one level finer: a
row approved before an amendment reads exactly like one approved at what was
merged.

The sentence gains three words and the reason, including the rebase condition:
name the commit in the question and in the answer, read the hash from `git log`
rather than from memory, and after a rebase treat an approval as standing only
if `git range-diff` shows equality for every commit of code. That is the
finder's own practice, generalised past its roles. **The evidence is thinner
than the rule it extends and the clause says so:** one instance, no count, and
that instance is a waiting slip rather than a record defect. What carries it is
that line 258's founding measurement had no harm either — the reviews happened
late rather than not at all, and the record of them is what went missing. Two
further points from the same observation were answered without a change: nothing
this document could carry can verify that a read happened, and a copy reporting
that waiting works for it is a counter-example to the fear rather than a
measurement against the figure. **Copies must take `WORKFLOW.md`.**

---

## 2026-11-03

**The founding measurement is restored to the absence rule** — `WORKFLOW.md`.
Item 114's entry said the clause was lifted out whole. It was not: the occasion
that produced the rule — two searches on 2026-10-04, the wrong file and then the
wrong pattern, both nothings written down as facts about a repository — did not
survive the move, and the announcement of 4af58d2 claimed no content was lost.
Both were wrong. Found by SimpleApp, with whitespace-tolerant searches over the
old and new text and the old counts as its control; the clause measures 510
characters to the start of the next one and 509 without the space that separates
them, which is a choice of boundary rather than a correction: a third copy
measures 510 and cannot reproduce 509, and nothing rests on it, because the
load-bearing check was that the old bullet minus one contiguous span equals the
new one. One sentence is added back, so the rule again carries the reason that
created it. **Copies must take `WORKFLOW.md`.**

---

## 2026-11-01

**A check that reports an absence is now a rule of its own** — `WORKFLOW.md`
(item 114). The clause saying an empty search is a claim about your method
before it is a claim about the world was added on 2026-11-01, as item 89,
*inside* the bullet about planting a fault in a protective test. Item 89's own
diagnosis was that the practice list is written about test runs because that is
where it was measured; its remedy then went into the very bullet whose framing
was the problem, 1,677 characters into a paragraph of 4,090.

Within hours it failed to fire three times, in two repositories, and none of the
three readers believed themselves to be testing anything: two comparisons here
(masked diff lines whose prefixes made pairing impossible; a forty-character
hash against an eight-character abbreviation) and a copy's search for a phrase
that a wrap had split, which reported an instruction missing from an entry that
carries it and drew a conclusion about a defect that did not exist. A fourth,
nine days older, came from a copy on request. Six failures of one rule, three
dates, two repositories.

So the clause is lifted out whole and made a bullet, covering any check whose
answer is *nothing found* — a search, a diff, a hash comparison, a count, a
parity loop — with the remedy stated as running the check against a case known
to contain the thing, and with the whitespace-tolerant pattern carried along,
since a phrase split by a wrap is invisible to a literal space and to the eye.
Wording was never what failed: item 89 wrote the right words in the wrong place.
The redaction bullet keeps its own instance of the pattern, where it was learnt.
**Copies must take `WORKFLOW.md`.**

---

## 2026-11-01

**Agreement between the two entry counts is not evidence** — `WORKFLOW.md` (item
113, observed by another copy). Item 111 says to count entries by `## DATE`
headings and never by bold runs. On the batch after the one that broke the bold
count, the two methods agreed, so a reader checking the rule there would have
found nothing wrong with it.

The reason is whitespace, not content. Across the four entries measured, the
instruction naming which file to take was present in all four, intact on a
single line in three, and at the start of a line in exactly one — and that one
line is the whole of the discrepancy. Which entry it falls in is decided by
where the paragraph wrapped, which no author chooses and none can see. One
sentence is added to item 111's clause saying so, because a method whose
reliability is a function of line breaks earns trust it cannot keep. **Copies
must take `WORKFLOW.md`.**

---

## 2026-11-01

**A base hash names a commit in whichever repository the speaker stands in** —
`WORKFLOW.md` (item 112, observed by another copy as a refinement of item 109).
The source states a copy's base by matching that copy's blobs against its own
history, which yields a commit at the source. The copy knows the same base as
its own merge commit for that content, a different hash. Both are correct and
neither resolves against the other, so a bare hash reads as a disagreement where
there is none.

Item 109 established that a copy's base is measured and never assumed; it did
not say whose history the resulting hash belongs to, which is the ambiguity that
makes two right answers look like two claims. Say which. The blobs are what
resolve it, and both ends already exchange them. **Copies must take
`WORKFLOW.md`.**

---

## 2026-11-01

**An entry is what follows a `## DATE` heading** — `WORKFLOW.md` (item 111,
reported by another copy while verifying its take of 38ad550). It counted three
new entries where there were two: the third bold line was a sentence naming
which file to take, not an entry title. It reported the recount rather than the
first count, and said the same confusion had reached it a fortnight earlier in
the same file.

The log uses bold at three levels — an entry's title, a rule inside it, an
instruction to the copies — so a bold count is never smaller than the entry
count and is often larger. Count `## DATE` headings. This matters at the copy's
end rather than the source's: a copy counts entries to work out its own gap,
which item 104 makes the copy's job, so a miscount takes the right files and
records the wrong history. **Copies must take `WORKFLOW.md`.**

---

## 2026-11-01

**Which taken files merge without the Maintainer's word** — `WORKFLOW.md` (item
100, asked by the seventh adopter, which held its adoption merge rather than
assume). *Documentation needs no approval* named three files, and
`Docs/check-rows.py` was on neither that list nor the code side of the sentence,
so the copies had settled on different practices: one took a documentation batch
because documentation needs no approval, another reported every take,
documentation-only ones included, as made on the Maintainer's word. Both are
defensible readings of one sentence and they are not the same practice.

The sentence now says which. A file taken from the source follows the same rule
as the files it carries, because a copy does not author it: it takes reviewed
bytes from a commit and `cmp` proves what it took, so a documentation take needs
no word. A checker release does, because a new check can newly fail a backlog
that was passing a day earlier — the hazard this document already answers by
letting a copy run a new checker against its own rows in a scratch clone first.
**Copies must take `WORKFLOW.md`.**

---

## 2026-11-01

**A quotation that paraphrase would falsify is exempt from redaction** —
`WORKFLOW.md` (item 80, proposed by another copy at its own Maintainer's request,
and the Maintainer's decision here). Four cases arrived on one day and they are
not one case. Two were quotations that cannot be paraphrased without making them
untrue: the Maintainer describing himself in the words of a role title, which
editing would misquote, and a tool's literal syntax, which editing would break
as documentation. One, which Snapshotter met from its side, was ordinary prose
that happened to contain the words with no session named. And one was this
repository's own: a redaction row restating the titles it had just removed,
which is the redaction undone and was already forbidden.

So the exemption turns on whether paraphrase would falsify the text, not on
whether quote marks are present. A rule written as *inside quoted text* would
have exempted that fourth case, which is the one that must not be. The search
that checks a redaction takes the same exemption, and the exemptions are
reported separately rather than passed over, because a quotation can name a
session for real. Measured by the proposing copy: a quote-aware search of twelve
lines, blanking backtick spans and double-quoted runs first, finds zero titles
named across its two row files where the plain search finds four. **Copies must
take `WORKFLOW.md`.**

---

## 2026-11-01

**Sixteen dates corrected in place, because the day was assumed and not read** —
`Docs/WORKFLOW-CHANGES.md`, `AGENTS.md`, `TODOs-Archive.md` (item 106, found by
the seventh adopter while confirming a take). Four entry headings in this file,
two sentences in `AGENTS.md` and ten archived closing notes said 2026-11-02 on a
day when `date` read Sun Nov 1 and every commit made that day is stamped
2026-11-01. It is not a typo written sixteen times: the day was decided once,
rather than measured, and then written consistently. `date` was available
throughout and costs nothing.

**They were edited in place, which the usual rule forbids**, so the exception is
worth stating narrowly. A correction is normally a new record and never a
rewritten one, and what that protects is a reader who believed something
substantive and acted on it. A date heading is ordering metadata instead: this
file is newest-first and headed by date, so four wrong headings make the
ordering lie about when, and adding a fifth entry to correct them while leaving
them standing would make the ordering worse rather than better. Nobody acted on
these. Where a figure has been relied on, the usual rule stands.

The substitution was checked rather than looked over. Sixteen lines were
replaced and sixteen written, and each one is identical to the line it replaced
once the date token is masked, so no other byte moved. The replacement date was
read from the clock and asserted equal to 2026-11-01 before anything was
written, because writing the correction from the same assumption that caused the
fault would have reproduced it.

**Copies must take `Docs/WORKFLOW-CHANGES.md`.** Three of the four headings are
already in five of them. `AGENTS.md` and `TODOs-Archive.md` are this
repository's own and do not travel.

---

## 2026-11-01

**Which review a review is** — `WORKFLOW.md` (item 105, asked by two copies
within an hour of taking the rule). *A review is a row* did not say which of the
two things this document calls a review it governs, and both copies said so.

It governs a review **of a target** — a body of code or prose read through for
findings. A peer's read of one row before it merges is the other sense, and is
not this: the approval stays recorded in the row that was read, under *When
another agent approves a row, the row says so*, and needs no row of its own. A
row-read cannot be claimed twice the way a target can, because the row already
carries a number and the reader was asked by name.

Both copies had already read it that way and one had taken the target sense up
for its own design reviews; the clause states what they worked out rather than
changing anything. The ambiguity is older than the rule — the word has meant
both throughout this document — and the rule inherited it. **Copies must take
`WORKFLOW.md`.**

---

## 2026-11-01

**A review is a row, filed before the reviewing starts** — `WORKFLOW.md` (item
83, raised by the Maintainer and settled by the spike in item 84). A review
takes a number, is picked up, and is worked on its own branch in a worktree
named for that number, like any other work.

The reason is that nothing else stopped two agents reviewing the same thing.
Every mechanism that prevents a double pick-up keys on the number — the worktree
directory collides, and the checker reports a row picked up on two branches. A
review had no number, so its branch name was a word somebody chose; two agents
reviewing one target pick different words and nothing notices until two sets of
findings arrive.

The existing rule about a split review was measured on a split made *on
purpose*, and its check runs at filing time — after both reviews are done.
Against an accidental duplicate it salvages findings rather than preventing
waste. And git is silent exactly where the risk is: when one review was split,
the branches touched 18 and 16 files with 13 in common, every source edit merged
cleanly, and the only conflicts were in the row files, which were never at risk.

**This was deliberately not done first.** It was raised with four alternatives
and the cheapest looked free, because the checker was thought to catch a double
pick-up already. The spike found it did not: the checker caught a number *filed*
on two branches and was blind to one *picked up* on two. So the order became
unambiguous worktree paths, then the `claimed` check, and only then this — which
now inherits both rather than inheriting nothing. Two of the four alternatives
became unnecessary on the way.

The row also names what the review covers — the paths or the commit range —
before the reading begins rather than after, so a second agent checks against a
claim that already exists. A review that finds nothing still leaves a row, which
is the point: it is then distinguishable from one that was never made. **Copies
must take `WORKFLOW.md`.**

---

## 2026-11-01

**Four changes in one take: a stale reason, two additions to the practice list,
and three corrections to the flowchart** — `WORKFLOW.md` (items 86, 89, 98 and
102). None of them interacts with the others; they travel together to save five
takes.

**Item 86.** The reason given for worktrees over clones was that a clone sees
nothing of another branch's rows. That was true when written and stopped being
true when the checker learned to read remote-tracking refs. Measured again: a
clone that has fetched catches the collision, and one taken before the other
branch existed misses it until a single `git fetch`. The conclusion stands and
its reason is now weaker and true — worktrees share refs and are always current,
a clone is correct only as freshly as it last fetched, and nothing reminds it.

**Item 98.** The planted-mistake rule says how to detect a plant that never
reached the code and said nothing about preventing the commonest cause. It now
says to commit the thing under test first, naming its path: `git commit -am`
sweeps it onto whichever branch you are on, so moving to another reverts it
there. That has happened twice, nineteen days apart, in different repositories.

**Item 89.** The rule to distrust a result that found nothing was written as if
only a test run could produce one. A `grep` that matches nothing and a `grep`
pointed at the wrong file both exit 1 and print nothing, so the status cannot
separate *absent* from *not looked for* and there is no count to read. Before
recording an absence, run the search against a case known to contain the thing.
Met twice in one afternoon, and both nothings were written down as facts.

**Item 102, from a review of the flowchart.** Three of its nine points were
real. The checks on main had no failure path, in the chart or in the prose,
although the prose gives a measured reason for running them — so it now says
that a failure is fixed on a branch of its own or the merge reverted, neither
optional and neither waiting, because every other branch is cut from main.
Housekeeping reached the merge without passing *Ask to merge*, which licensed in
the chart what the text forbids; it now goes through the gate like anything
else. And the last node told every reader to tell the copies, which only the
source can do: it is scoped, and says *travelling file* now that the term
exists.

A fourth, smaller: a parked row had no way back to *Maintainer says 'do N'* and
now has one. Three of the review's points were weaker than stated and are left —
the push loop not revisiting the re-read, the row closing before the checker,
and a formatting failure looping to *Do the work* — and two were wrong about
what the chart says. Its proposed fix for a number taken in another clone was to
renumber the row, which *Numbering* forbids in terms. The chart was rendered and
read before this was called done. **Copies must take `WORKFLOW.md`.**

---

## 2026-11-01

**"Copy" meant both a repository and a file, and the two are now named apart** —
`WORKFLOW.md` (item 103, found at the source after it corrected a copy for
something that was not a mistake). *The source and its copies* now says plainly
that a **copy** is a repository working from the source, and that the files it
keeps identical are **the travelling files** — this document and the five in
`Docs/`.

The overload was the document's own. It says "Every other repository works from
a copy" and "A copy is never amended locally", and it also said "Keep the copies
byte-identical", which means the files. Copies have inherited the second sense
in their own instructions.

What made it worth fixing rather than tolerating is that the counts coincided.
Two repositories, independently and hours apart, reported a take as "all six
copies `cmp` identical" meaning the six files — at a moment when there were also
six repositories holding them. That sentence is true in one reading, unverified
in the other, and indistinguishable between them, and a parity report is the one
place this process cannot afford it. The source corrected one of those sessions
twice before checking its own vocabulary.

One sentence changed: "Keep the copies byte-identical" is now "Keep the
travelling files byte-identical". *Travelling file* was already this document's
idiom and is simply named now. "The first copy of a file" is left alone: it says
*of a file* and cannot be read as a repository, and rewriting text that is not
ambiguous is the churn the wrapping rule warns about. **Copies must take
`WORKFLOW.md`.**

---

## 2026-11-01

**The adoption section answers the seven things adopters have had to ask** —
`WORKFLOW.md`, `Docs/TODOs.md` (items 95, 96, 97 and 99, all reported by
repositories adopting). Seven repositories have now walked that section and
every one needed a message for something it did not say. Four rows, one section,
one take: the sentences overlap and could not sensibly be separated.

**What stays at the source.** The section said a new repository needs this file
and `Docs/` and nothing else, beside a source tree visibly holding an
`AGENTS.md` and a skill. It now says those are the source's arrangements for
working *on* the process rather than part of it, and that an adopting
repository's own instructions and skills are never touched by a take. Two
adopters asked this independently.

**Installing a template is three deletions, not one.** The section named only
the comment. Each template's own comment also names an example row or entry, and
`Docs/TODOs.md` carries a `<PROJECT>` placeholder that neither mentioned. The
section now names all three and the template's comment names the placeholder.

**A repository with no commit has nothing to branch from.** The instruction to
put the adoption on a `technical/` branch carried an unstated precondition, and
two repositories arrived without it. Commit what the repository already holds
directly on main as the root commit, then branch: a root commit has no parent,
so there is nothing to merge it into — it creates main rather than changing it,
which is why *Main is never committed to directly* does not reach it. This was
raised once, declined, and reversed when the second case arrived (item 99).

**The first row is filed open if it leaves anything undone**, and the commit
filing it takes `FEAT-<number>:` even though the branch around it is
`technical/`. **And "every commit message starts with a tag" is scoped** to the
repository the process governs: where a repository keeps its rows apart from its
code, the code keeps whatever convention it already had. Two copies had read the
unqualified sentence two different ways.

**Two paragraphs are new.** The rows need not live in the repository whose work
they describe — a repository that must keep these files off a remote it does not
control may keep them in a repository of their own, and every sentence about
*the repository* then governs that one, with the row naming the code's branch
and commit. And a list of what a repository records in its own instructions,
which seven adopters have each had from a message instead.

**A named hash is a convenience**: check it is still the tip and take the tip if
it has moved. The section said to take the tip and then everyone sent a hash.
**Copies must take `WORKFLOW.md` and `Docs/TODOs.md`.**

---

## 2026-10-09

**A new check, `claimed`: a row picked up on two branches at once** —
`check-rows.py`, `Tests/check-rows-cases.sh` (item 87, from the spike in item
84). `complete` has reported a number *filed* on two branches since item 68. A
number *picked up* on two was invisible, and nothing else caught it either.

`filed_on_another_branch` counts a branch only if the number is absent from its
merge base. That guard is correct for what it was written for, and it is exactly
why this case slipped: every row being picked up came from main, so it is
inherited on both branches and excused on both. Measured in the spike: two
agents ticked `Picked up` on the same row and the checker exited 0 on both
branches, before either merged.

Nor does anything outside the checker help. Git's one-worktree-per-branch
guarantee keys on the branch name, so two short names make two branches; and the
worktree directory collides only where the path is keyed on the number, which
one copy was not doing until item 85.

The check compares the **transition**, not the value: the box must be `[x]` here
and `[x]` on the other branch while the merge base has `[ ]`. Comparing the
value instead would report every branch that happened to be open while an item
was worked, which is a check people learn to skip — one of the three cases
exists to hold that guard in place, and removing it turns that case red.

**One case it cannot see**, found while writing the fixture: two byte-identical
pick-up commits become one commit object, so both branches point at it and no
transition exists to find. Differing commit messages or a second's difference in
time avoid it, and the docstring records it rather than leaving it to be
rediscovered.

**Copies must take `Docs/check-rows.py`**, and nothing else — the cases stay at
the source (item 81). A change to the checker is announced on its own and at
once, and nothing is merged on top of it here until it has been (item 82). Run
it against your own rows in a scratch clone before taking it (item 71): this
release adds a check that can fail on an existing backlog.

---

## 2026-10-04

**An item's worktree is named for its number alone, and that is what stops two
agents working the same row** — `WORKFLOW.md` (item 85, found by item 84's
spike). The section on working in a worktree gave two derivations of a
worktree's path and made three claims that were true of only one of them.

The command shown for an item produces `../<repository>-todo-00077`: no
`feature/`, no short name. The sentence after it said a worktree is "named after
its branch with the slash turned into a hyphen", which for the same branch gives
`../<repository>-feature-todo-00077-short-name`. It then said every worktree
name is derived from its branch, and that `git worktree list` reads the same in
both of its columns — both true for a `rows/` or `technical/` branch and neither
true for an item.

**The ambiguity sat on the only lock there is.** Measured: with the number-keyed
path a second agent taking the same number under a different short name fails on
the directory, exit 128; with the short name in the path the same attempt
succeeds, exit 0, and two worktrees are live on one row. Git does not prevent
it, because its one-worktree-per-branch guarantee keys on the branch name and
the two short names make two branches. The checker did not either: it reports a
number *filed* on two branches and is blind to one *picked up* on two, which is
filed separately.

So the paragraph now states the item form explicitly and says why, scopes the
two convenience claims to the branch kinds they hold for, and adds one measured
consequence: `git worktree add` creates the branch before it tests the
directory, so a blocked attempt leaves a branch with no worktree, which the
stopped agent should delete.

Nothing about `rows/` and `technical/` changes. **Copies must take
`WORKFLOW.md`.**

---

## 2026-10-04

**A copy may take on the log without waiting for a message, and the source must
not merge past a release that goes on its own** — `WORKFLOW.md` (item 82,
reported by the copy it happened to). Two rules meet here and only one of them
was being kept.

A change to the checker is announced on its own and at once, because a branch
cut before it closes its rows under the old checker. Item 77 was that change.
Items 78, 79 and 81 were merged on top of it before anything was announced, so
both announcements named the same commit and the separation existed only because
each message listed one file. A copy that read the log and took what an entry
named got both batches together — and one did, correctly, while the second
message was still in flight.

**So taking on the log is correct and this document now says so.** A session
that cannot poll will often meet the log before any announcement; that is the
normal case rather than the exception, and making a copy wait on a message would
put the slowest part of this process on the critical path. An entry that names
files is the instruction.

The obligation therefore runs the other way: at the source, nothing is merged on
top of a change that must be taken on its own until that change has been
announced. Only the source knows what is coming next, and a rule whose
compliance depends on the announcer's wording rather than on the state of the
repository passes until somebody stops reading messages.

Found only because a copy reasoned about the mechanism instead of reporting its
result: all four reports came back clean, because all four had been told to take
one file. **Copies must take `WORKFLOW.md`.**

---

## 2026-10-04

**Correction: the checker's test cases do not travel, and item 77's entry below
says they do** — `Docs/WORKFLOW-CHANGES.md` (item 81, caught at the source
before the announcement). That entry names `Tests/check-rows-cases.sh` in its
file list and tells copies to take it. No copy holds that file, none ever has,
and the parity check covers six files that do not include it.

**For a checker release, take `Docs/check-rows.py` and nothing else**, as every
earlier checker entry in this log says. A copy that followed the wrong list
would have created a file in its own tree that nothing there runs.

The cases stay at the source by design: they are what stands between a change
and four repositories taking it, and they exercise the source's own checker.
What a copy does instead is run the new checker against its own rows before
taking it, which is item 71 and is the step that matters on the receiving side.

Recorded as a new entry rather than by editing item 77's, because a correction
here is a new record and never a rewritten one. Nothing had been announced when
this was found, so no copy acted on the wrong list. **Nothing to take for this
entry.**

---

## 2026-10-04

**"Read the number" becomes "read the passed number"** — `WORKFLOW.md` (item 79,
measured in a third copy on a third toolchain). Item 74 described two shapes a
run can take when it has tested nothing: no count line at all, and a count line
reading zero. There is a third, and it defeats the wording rather than the rule.

A name filter matching nothing exits **zero** and prints a count that is
present, is not zero, and says every test was skipped — across that copy's
suite, 1,194 of them. A check requiring a count line passes it. A check reading
the number passes it too, because the number is large and reassuring. Only
reading the **passed** count rejects it.

The same run of measurements confirmed the rest of the rule on that toolchain: a
source that does not compile exits non-zero with a count line whose text is
words rather than a number, and a plant that compiles and breaks behaviour exits
with the same status as the compile failure, so the status says that something
went wrong and not what.

This is the price of a rule that names no toolchain, and it is worth paying with
the wording fixed rather than by naming one: "the number" has no referent until
a reader supplies one, three copies supplied three different referents, and the
third broke the sentence. The bullet also gains that copy's harness as one
clause — a baseline that must print a passed count above zero before any plant
is trusted, a plant counted as caught only when the run exits non-zero and
printed a failed count, and every other non-zero exit reported invalid rather
than scored.

Corrected in place, as item 72 corrected item 70; the entry carrying the weaker
wording is left as written. **Copies must take `WORKFLOW.md`.**

---

## 2026-10-04

**A redaction is verified by searching for what should be gone, not only by
comparing what changed** — `WORKFLOW.md` (item 78, found at the source). The
rule already said to verify the text outside the checker, word for word with
whitespace flattened. That shows what was removed. It cannot show what was
missed.

The trap has now been met three times by this process. A redaction done with
literal replacements leaves exactly those occurrences that a wrap has split
across two lines, which no pattern containing a single space can see. The first
redaction met it and solved it. The second met it again, found three such
phrases by counting, fixed them with whitespace-insensitive patterns — and still
left five, because what it counted was which rows had changed, which was true,
and not whether any instance remained, which was not.

Those five were found on 2026-10-04 by a search run for an unrelated reason, in
rows closed up to five days earlier; a sixth had been added the same day by a
row describing the rule itself. All six were corrected, each by a single
word-level substitution verified against the text before it, with every other
word in those rows unchanged.

The addition is one sentence: after the replacement, search the whole file for
the class with a pattern that matches across a line break and require zero hits.
One `grep` with `\s+` between the words. **Copies must take `WORKFLOW.md`.** The
backlog that held the six is the source's own and travels to nobody, but any
repository that has done a redaction by hand may want to run the same search
once.

---

## 2026-10-04

**`order` now checks both halves of a two-part archive, not just the table** —
`check-rows.py`, `Tests/check-rows-cases.sh` (item 77, found in this repository
by doing it). In the two-part shape a closed row is a table line and a `### N.`
body, and both are written in number order. Only the table was checked.

`parse` merged a body onto its table row by taking the body's text and dropping
the line number read beside it, so the row kept the table's line and `order`
compared table lines with table lines. A table in perfect order whose bodies
were in some other order passed silently, for as long as the shape has existed.

When the fixed check first ran against the repository that owns the process, it
found **nine** bodies out of place, the oldest at rows 33 and 34. The cause is
arithmetic rather than carelessness: each closing body had been appended to the
end of the file, which is correct only while rows close in ascending order, and
rows are picked up in whatever order a Maintainer chooses. The nine were
corrected in the same change by moving whole sections, verified before replacing
anything — same count, same numbers, no body's text altered, every non-blank
line present afterwards unchanged.

Four cases: a table in order with its bodies reversed, which the old checker
passed; both halves disordered, which it already caught; and two innocent cases,
both halves ordered and the one-line shape, which has no bodies to order.

**This matters to a copy only if its archive is in the two-part shape**, which
is each copy's own decision and still item 22's open question — the templates in
this folder are unchanged and a new repository still starts in the one-line
shape. A copy already in the two-part shape should expect to find some: this one
had nine. **Copies must take `Docs/check-rows.py` and
`Tests/check-rows-cases.sh`**, and because this is a change to the checker it is
announced on its own and at once rather than batched.

---

## 2026-10-04

**A run that reports nothing may not have run: the exit status and the test
count answer different questions** — `WORKFLOW.md` (item 74, found by one copy
and measured by two others). The practice list's planted-mistake rule already
said to distrust a result that found nothing and to branch on the exit status.
It now says what the status cannot do.

One copy hit the case: a deliberate break that did not compile, a run reporting
no failing tests, and an empty result reading exactly like a test protecting
nothing. Its own first account was that the run had exited zero. Re-measured, it
had not — the command was piped, so the pipeline carried the filter's status and
not the compiler's, which is the oldest rule in this document rather than a new
case.

Two copies then measured the ground independently, on two toolchains, each
reproducing the other's figures. A source that does not compile exits non-zero
under both drivers, but under one of them with the same status a real test
failure gives. A filter matching nothing exits **zero** under both and is
reported as success; one driver prints no count line at all, the other prints a
count of zero.

So the rule is to require the count **and read the number**. Requiring the line
is not enough, and that weaker version was this change's first draft, offered by
the session whose habit it was and corrected by the session that measured it
before it was written down. The entry also records what the figures are not:
single runs on one version of one toolchain each, and a ranking of which case
lies most convincingly is advice for a reader rather than a priority for
tooling, since a script branching on the status is equally blind to both filter
cases.

Held deliberately for four days' worth of company rather than announced alone:
items 70 and 72 had already edited this bullet twice in a week, and item 12
measured what repeatedly revising a published section costs the copies. It
travels with item 76. **Copies must take `WORKFLOW.md`.**

---

## 2026-10-04

**Item 71's illustration is corrected: the defect was found on the take's own
branch, not on main** — `WORKFLOW.md` (item 76, reported by the copy whose
incident it was). The sentence ended "what is not reasonable is meeting the
answer for the first time on main", and the entry below said the defect "was met
on main rather than in a clone". Neither is what happened.

That copy took the release on a `technical/` branch in a worktree; the failing
run and the one-line fix were the next commit on the same branch; main saw only
the merge, once the checker passed. Before the take, main had been checked by
the old checker. The new checker never ran against main in a failing state.

The rule is unchanged and so is the clause that mattered, "found after the take
rather than before it". What changes is the moral, and the session that lived it
supplied a better one against its own sequence: the gain from a scratch clone is
learning the answer **before committing the take at all**. A clone answers in
one command with nothing committed; that take instead held a commit that needed
a fix commit behind it. So the cost is not exposure — it is that the answer
arrives when you are already committed.

The entry below is left exactly as written, because a correction here is a new
record and never a rewritten one (items 59, 60 and 62). **Copies must take
`WORKFLOW.md`.**

---

## 2026-10-03

**The planted-mistake figures are corrected, and the warning is the stronger
half** — `WORKFLOW.md` (item 72, recounted by the session that supplied them).
Item 70 shipped figures from a summary written from memory. Counted from that
repository's rows a few hours later, every one was out: seven plants made
nothing fail rather than six; four exposed real gaps and three were savings, so
they do partition; and the four gaps produced four new tests **and one assertion
added to an existing test**.

The larger correction is the other number. Item 70 said two plants were wrong
rather than the code being right, and implied they were among the six. They were
beside them, and there were eight: five never reached the code — a pattern that
did not match, a `git checkout` that had reverted the change under test, a
multi-line pattern the shell mangled — and three were sound runs whose result was
misread, one of them a run reported as finding nothing that had crashed with a
failed precondition and exit 1.

So the rule now says to expect the plant itself to be wrong at least as often as
the test is weak, and carries what the reporting session concluded: none of the
eight was caught by reading the output, every one by distrusting a result that
found nothing, and five would have been caught by branching on the exit status.
That is this document's oldest rule meeting the practice list, and it arrived in
four disguises in a single day.

Corrected before any copy took item 70, which is why this is one commit rather
than four takes. **Copies must take `WORKFLOW.md`.**

---

## 2026-10-03

**A copy may run a new checker against its own rows before taking it** —
`WORKFLOW.md` (item 71, invented by two copies on the same afternoon). *Taking a
file from the source* now says so, with the reason: the source's cases prove the
checker behaves as described, and only a copy can say whether that behaviour
passes its own backlog. One copy ran the new checker against a scratch clone of
its main before taking item 67's release; a second did the same within the hour,
in a throwaway clone, exercising all three of the new checks. Neither was asked.

The same afternoon a third copy took that release and the new check failed at
once on a blank line that had sat in its `TODOs.md` for seventeen days. The
defect was real and the fix was one deletion, but it was met on main rather than
in a clone, which is the difference this sentence is about.

It is written as what a copy may do and why, not as a step. Skipping it is
reasonable when nothing is open and the backlog is known clean; the sentence
exists so that skipping it is a decision rather than an omission. **Copies must
take `WORKFLOW.md`.**

---

## 2026-10-03

**The planted-mistake rule carries its measurement** — `WORKFLOW.md` (item 70,
measured in a repository that uses this process). *Show that a protective test
can fail* has been in the practice list from early on with nothing behind it. It
now says what the practice turned up across one day of fifteen items there: six
plants made nothing fail, four of those exposed real gaps and became four new
tests, others were savings with no observable effect, and in two the plant itself
was wrong rather than the code being right.

The last figure is the one worth having. A plant that proves nothing is usually
read as a weak test; sometimes it is the planter misunderstanding the code, and
the rule now says to expect that and to record what was planted, which suites
failed and with how many issues — so that a plant which found nothing is
distinguishable from one that was never made.

The sentence lists the figures rather than summing them, because the report does
not say whether the two wrong plants are among the six, and this document does
not invent arithmetic it was not given. **Copies must take `WORKFLOW.md`.**

---

## 2026-10-03

**A row records who approved it and when** — `WORKFLOW.md` (item 69, found in a
copy). Where the Maintainer has asked two agents to confer before merging each
other's work, the conferring lived only in messages. In one day there, two rows
merged while their approval was still in flight and one review was written after
the row had landed. Nothing was lost — the reviews happened late rather than not
at all — but a row that was reviewed looks exactly like one that was not, and a
message is gone when the session holding it ends. That is the argument this
document already makes about rows, applied to the one thing the rows were not
recording.

**The other half of the proposal was left out, and the text says why.** A rule
that makes a merge wait for another session's answer stops when that session
stops, and nothing here can tell a session that is thinking from one that has
ended. The copy that proposed it agreed before this was written: both halves
would have worked there that day because the other session was alive and
answering, and a rule that makes an agent wait on a session that has stopped
makes it stop too. **Copies must take `WORKFLOW.md`.**

---

## 2026-10-03

**The checker says when another branch filed the same number differently** —
`Docs/check-rows.py` (item 68, found in a copy). Two sessions there filed the
same number at the same time. The rule was not at fault — *Choosing a number on
a branch* says to look at main and at every open branch — but nothing reported
the collision: the checker was clean on both branches, and it surfaced only when
a worktree directory name already existed, by which point commits had landed on
the other session's branch.

`complete` already reads other branches to excuse a gap. The same read now
reports a number this branch files that another branch files with different
text, and names the branch, as it does when it excuses one.

Two cases stay silent and are why the text is compared rather than the number
alone. The same number with the same text is one row seen twice, which is what a
take looks like while one branch holds a row it took from another. A number both
branches inherited from their merge base was filed once, before they diverged. A
check that fired on either would be one people learn to skip, which is worse than
the silence it replaces. Both are cases in the suite.

**Copies must take `Docs/check-rows.py`.**

---

## 2026-10-03

**The checker reads the lines around the table, not only the rows** —
`Docs/check-rows.py` (item 67, found in a copy). A Markdown table needs a blank
line before it, and a blank line inside it ends it, so the rows below that blank
render as text. Neither condition changes how this script reads a file, so a
copy whose closing script collapsed repeated blank lines took the blank out from
in front of its header row and left two at the end: the file stopped rendering
as a table and every check passed, through three merges. A reader caught it by
eye.

`shape` now reports a header row with no blank line before it, a blank line
inside the table, and a file that ends with a blank line. The scan stops at the
first line after the table that is neither a row nor blank, which in the
two-part shape is `## The rows`, so the bodies below — which may quote a row
line — are never read as part of the table. Four cases, including that one,
which must pass.

**Copies must take `Docs/check-rows.py`**, and this is announced on its own, as
a change to the checker always is.

---

## 2026-10-03

**The collision rule names the check that actually fails** — `WORKFLOW.md`
(item 66, out of item 64, prompted by the repository that found it). *Choosing a
number on a branch* said that two branches taking the same number shows up as a
merge conflict and as a failing `unique` check. That was true of no version of
the checker: before item 64 nothing fired at all, and now the check that fires
is `shape`, because the duplicate is inside one file while `unique` compares the
two files with each other. The sentence now says so, and says that the failure
appears if the conflict is resolved by keeping both rows.

The rest of that rule was checked and left alone: the second branch to merge
takes a new number, because its row has not been closed yet, and the ban on
renumbering does not contradict it, since that ban is about rows already on
main.

A case comes with it, in this repository's own suite rather than in anything
that travels. Every case for item 64 wrote the duplicate by hand; this one
produces it the way the document says it arises — two branches file the same
number, the second merge conflicts, the conflict is resolved as the rule
prescribes — and it is the only case that would notice if the two sections
stopped agreeing with each other. It reports WRONG against a checker with item
64's fix removed. **Copies must take `WORKFLOW.md`.**

---

## 2026-10-03

**The adoption section says which commit, what stays identical, and which
branch** — `WORKFLOW.md` (item 65, reported by a repository that had just
adopted the process). *Adopting the workflow* said to copy this document and
`Docs/`, and left three things to be asked for: which commit to take, that the
three templates stop matching once installed, and what branch carries the
adoption commit in a repository that has no row files yet.

It now says to take each file from a commit on the source's main and from the
tip rather than a hash somebody sent, with the command; that the checker lands
644 that way and belongs at 755; that the templates become the repository's own
files on installation, so the byte-identical rule covers this document and the
five files of `Docs/` and nothing else; and that the adoption goes on a
`technical/` branch, because there is no row to put it on until it is finished.

Three repositories had already walked that path with a message filling the gaps,
and the fourth asked rather than guessing, which is how the gaps were counted.
**Copies must take `WORKFLOW.md`.**

---

## 2026-10-03

**The checker sees a number repeated inside one file** — `Docs/check-rows.py`
(item 64, found by a session in a repository adopting the process, on its first
day with it). `parse()` keyed rows by number, so a second row carrying a number
already seen replaced the first before any check ran. `unique` could not see it
either: it compares the two files with each other, not a file with itself. The
run then exited 0 while the file held a row that nothing counted.

**The reason it matters more than its size suggests is the finder's, not
mine.** `WORKFLOW.md` says a number taken by two branches shows up as a conflict
in `TODOs.md` and as a failing `unique`, and it says to resolve such a conflict
by keeping every row either side filed. Follow that and both rows land in one
file, `unique` stays green, and the earlier row is gone without a word. The
document prescribed the path that defeated the check.

Measured in three variants, run unpiped: two rows numbered 1 in `TODOs.md` exits
0 and reports "1 open" where `grep -c` prints 2; the same two in
`TODOs-Archive.md` exits 0; and `1, 2, 2` written over `1, 2, 3` on a branch
exits 1 for the lost row while saying nothing about why it was lost. All three
now fail at `shape`, which names both lines. Four cases cover it, including one
that must still pass — a row quoting another row's line inside its description —
and removing the fix makes six assertions report WRONG.

The docstring is corrected with it: `shape` now says no number appears twice
within one file, and `unique` says what it actually does, which is that no
number is in both files at once. **Copies must take `Docs/check-rows.py`**, and
this is announced on its own and at once, as a change to the checker always is.

---

## 2026-10-03

**A reassurance in an entry is checked before it is written, and one here was
wrong** — `WORKFLOW.md`, `Docs/WORKFLOW-CHANGES.md` (item 62, reported by a
session in a copy). The redaction rule asks an entry to say what class was
removed and whether history was rewritten. It now also says that an entry
claiming a travelling file was unaffected has made a claim about that file, and
that the claim is checked against the file at that commit before the entry is
written. That is one `grep` against `git show <commit>:<path>`.

The reason is the asymmetry between the two ways of getting it wrong. A copy
told nothing goes and looks; a copy told there is nothing to take stops looking.
The second spends the reader's attention instead of merely failing to earn it,
and the reporting session says plainly that it would have stopped there.

**The correction.** The entry for the session-information redaction of
2026-09-28 says that none of the six canonical files ever carried that class. At
that entry's own merge, `WORKFLOW.md` carried two role titles on one line. They
were added two items earlier, in the section about addressing another agent, and
were removed on 2026-09-30 by the item that took the last session titles out of
the travelling documents. So a copy reading that entry to decide whether the
redaction reached it was told there was nothing to look at, while the class sat
in the one file it takes.

Written here rather than into the entry it corrects, for the reason items 59 and
60 gave: editing an entry in place is the act the rule against reopening the
archive forbids for rows, and a copy reads this log newest first. **Copies must
take `WORKFLOW.md` and `Docs/WORKFLOW-CHANGES.md`.**

---

## 2026-10-01

**Two corrections to this log: what item 55 removed, and a merge its rewrite
entry missed** — `Docs/WORKFLOW-CHANGES.md` (item 60, both reported by a session
in a copy). Neither changes a rule. Both are things a copy needs from the log and
could not get.

**Item 55 was a redaction, and its history was not rewritten.** The entry says
that no travelling file names a session title and does not say that this was a
removal, what class of thing went, or what happened to the history. Under the
rule written the next day it should have said all three. The class removed was
session titles. History was left alone: 10 of this repository's 39 distinct
`WORKFLOW.md` blobs still hold one, none of them on main, and so does every copy
that took the file before 2026-09-30. What a copy does about its own history is
that copy's Maintainer's decision; this entry exists so that the decision can be
made with the facts, and the source neither makes it nor asks for it.

**The rewrite of 2026-09-28 invalidated three announced merges, and its entry
names two.** The third is `a963c8c`, the merge that carried the one-chart change,
which became `1c88e31`. At least one copy records `a963c8c` as the source of a
take, so a copy holding it reads that entry, finds two merges listed and has no
explanation for its own. The mapping went out in a message at the time; the
message is the half that does not survive, which is the argument of the rule in
the entry above this one.

Both corrections are written here rather than into the entries they correct,
because editing an entry in place is the act the rule against reopening the
archive forbids for rows, and because a copy reads this log newest first.
**Copies must take `Docs/WORKFLOW-CHANGES.md`.**

---

## 2026-09-30

**A redaction reaches the copies, and the entry has to say so** — `WORKFLOW.md`
(item 59, reported by a session in a copy). The redaction rule written yesterday
covered the source's own files and its history and stopped there. A copy that
had already taken the file still holds the words, in its working tree until it
takes again and in its history afterwards, and nothing told it that a redaction
had happened at all.

The rule now says that such an entry states that a redaction happened, names the
class of thing removed rather than the words, and says whether the history was
rewritten as well — and that what a copy does about its own history is that
copy's Maintainer's decision, which the source reports to and does not make. The
section on this log says the matching half: an entry can carry something for a
copy to decide rather than to take.

Two facts about entries already here, since the rule is new and they predate it.
The entry for the session-information redaction does say its history was
rewritten, and gives the hashes it invalidated. The entry for the removal of
repository names does not say either way, and the answer is that history was left
alone: the names removed from the canonical files are still in this repository's
own history, and in every copy's. Nothing is exposed by that today — no
repository here has a remote — and whether to do anything about it is each
Maintainer's call. **Copies must take `WORKFLOW.md`.**

---

## 2026-09-30

**No rule in `WORKFLOW.md` depends on looking up an item** — `WORKFLOW.md`
(item 53, reported by a session in a copy). A rule in *Rows* pointed at an item
number for part of what it was saying, and a copy holds no archive of the
source's rows, so that half of the rule was unreadable in three repositories out
of four and would have been unreadable to the public once a copy is published.
It now names the rule in this document that it was pointing at, which any reader
has in front of them.

Counted before deciding, which is what the row asked for: `WORKFLOW.md` had one
such citation, the templates have none, and `Docs/check-rows.py` has ten. The ten
stay. Each is parenthetical — the comment states the measurement and the reason
in full and the number is provenance — and that file is kept byte-identical in
every copy, so rewriting comments would cost every repository a take for nothing
a reader gains. **Copies must take `WORKFLOW.md`.**

---

## 2026-09-29

**Redacting an archived row is written down, with what a history rewrite costs**
— `WORKFLOW.md` (item 56, reported by a session in a copy, decided by the
Maintainer). *Rows* said the archive is never reopened and gave no way to remove
words that cannot stay. Two repositories improvised one within two days, in both
directions, and `check-rows.py` objected to neither, because `preserved`
compares only the rows closed since the base ref and is blind to a row archived
earlier.

The rule now distinguishes the two acts. Reopening a decision is still forbidden:
a row that is wrong gets a new row. Redaction removes words — private
information, a local path, a name that is about to be published — and leaves the
decision, the measurement and the reasoning as they were. Three things make it
honest: the Maintainer decides each one, the row says that a redaction happened
and what class of thing went, and the text is verified outside the checker, word
for word with whitespace flattened, before the commit.

It also says what rewriting the history costs, since that is the half nobody
expects: every commit from the first affected one changes its hash, so any hash
already published stops resolving, and the repository owes the old and new hashes
for anything it had published. A copy should verify with `cmp` against the files
from then on rather than by a hash. **Copies must take `WORKFLOW.md`.**

---

## 2026-09-29

**No session title appears in the travelling documents** — `WORKFLOW.md`
(item 55, raised by a session in a copy, decided by the Maintainer).
*Addressing another agent* said that four sessions shared two names and gave both
titles. The Maintainer's ruling that session information is private — how
sessions are named, listed and addressed — covers a role title, and the sentence
survived item 47's pass only because that pass hunted tools, references,
identifiers and paths, and a title is none of those.

The instance stays, because a rule keeps the measurement that produced it: four
sessions in this process answered to two role titles between them on one day. What
goes is which two, replaced by the thing the reader actually needs — a title says
what a session does and nothing about which repository it does it in. No
travelling file now names a session title. **Copies must take `WORKFLOW.md`.**

---

## 2026-09-29

**The flowchart draws the row that is filed and started at once** —
`WORKFLOW.md` (item 57, reported by a session in a copy). *Where a new row is
committed* has had three cases since item 17: a row out of an open branch's work,
a row filed for later, and a row filed and started in the same breath, which goes
on the item's own branch as the filing commit followed by the pick-up commit. The
chart had two paths, both through a merge into main before "do N", so a reader
following the picture believed every row reaches main before any work starts.

The chart now has a third path, from the row straight to the pick-up, labelled
for that case, and the path to main is labelled "filed for later" rather than
claiming the item's own branch as well. Rendered before merging: 31 nodes, 36
edges, 2961 by 12129 pixels at scale 3, and read rather than counted. **Copies
must take `WORKFLOW.md`.**

---

## 2026-09-29

**No host's worktree tool is named, and the trap it warns about stays** —
`WORKFLOW.md` (item 54, reported by a session in a copy). *Where worktrees live*
named one host's worktree tool, the directory it uses and the ref it branches
from, while *Addressing another agent* says that a host's mechanics belong in a
repository's own agent instructions. The paragraph exists for a good reason: that
tool puts worktrees inside the checkout, which this section forbids, and branches
them from a remote's default branch, which does not exist in a repository without
one. Deleting the warning would have saved a reader from host-specific text and
handed the next agent the trap.

So the warning is kept in the general form — a host may offer a worktree tool,
and one such tool does both of those things — and it ends by saying that which
tool a host has belongs in the repository's own agent instructions. A repository
whose host has such a tool can name it there. **Copies must take `WORKFLOW.md`.**

---

## 2026-09-29

**The remote section stops counting its own changes, and nothing claims that no
repository has an origin** — `WORKFLOW.md` (item 51, reported by a session in a
copy reviewing the document). The section opened by saying three things change
when a repository gains an origin. It then said "three of the four changes
above" and listed four, and called a fifth "the fourth change". The count was
right when item 35 wrote it and was not revisited when items 41 and 42 drew the
steps, so the fix is to stop counting rather than to correct the number: the
section says what changes, and the flowchart sentence names the steps it draws
without numbering them.

Three sentences also asserted that no repository using this process has a remote
— above the flowchart, in *Where worktrees live* and at the head of the remote
section. That is a fact with an expiry date, since a copy is being published. The
guidance each one carried is kept and the claim is gone: a reader whose
repository has no remote can ignore the dashed steps, and a host tool that
branches from `origin/<default-branch>` is no use where that ref does not exist.
The third place was not in the review; it was found by grepping for the claim
after fixing the two that were. **Copies must take `WORKFLOW.md`.**

---

## 2026-09-29

**The document says "at the source" where it means the source** — `WORKFLOW.md`
(item 52, reported by a session in a copy reviewing the document). The first
line sets the scope: how work is chosen, done and closed *in this repository*,
which in a copy means the copy. Five later sentences used the same words for the
repository that owns the process, so each of them claimed, to a reader in a copy,
that something had happened in that copy. One contradicted itself outright: "this
step gets skipped, in this repository and in a copy that reported it".

The dangerous one was in *Who decides what*. It read that documentation needs no
approval and named this file among the ones merged into main without asking,
while *The source and its copies* says a copy is never amended locally. A reader
in a copy was told, in one document, both that it may merge a change to this file
and that it may not. It now says that this file is the exception in a copy, where
it is never edited but replaced by taking a new version, and that at the source it
merges like the rest of the documentation.

The other four now say "at the source". After the change, "here" is used only for
this document or the file under discussion, and "this repository" only where the
reader's own repository is meant, which is the distinction the first line relies
on. **Copies must take `WORKFLOW.md`.**

---

## 2026-09-29

**The remote section is one line per paragraph, like the rest of the document**
— `WORKFLOW.md` (item 45, 4384f01). Whitespace only: not a word changed. *When
the repository has a remote* had been hard-wrapped at about 80 when it was
written, while every other section of `WORKFLOW.md` is written one line per
paragraph; its longest line was 87 where the others run from 156 to 1,096.
Mixed shapes in one file mean every editor guesses, and a guess either way
produces a diff that is mostly rewrapping, which is what the width rules exist
to prevent.

The section's text is identical once whitespace is flattened, nothing outside it
was touched, and the fenced command is as it was. 51 lines become 24, which
includes the second blank line item 42 left behind when it removed that
section's chart. A copy taking this will see a diff of 11 insertions and 38
deletions in one file and can confirm the same way: flatten the whitespace and
compare. **Copies must take `WORKFLOW.md`.**

---

## 2026-09-28

**Session information is out of the checked-in files, and out of the history**
— `Docs/WORKFLOW-CHANGES.md` here, plus files that do not travel (item 47,
decided by the Maintainer). How sessions are named, listed and addressed is
private, and it is now absent from this repository's own `AGENTS.md`, its rows
and its git history. None of the six canonical files ever carried it:
`WORKFLOW.md` says on purpose that the mechanism depends on the host and belongs
in a repository's own agent instructions, so the rules are unchanged and there is
nothing to take on that account.

**What a copy must know is that history here was rewritten.** Forty-one commits
were replaced, from the one that first carried such information to the tip. Five
hashes that this repository had published in these files no longer exist and have
been corrected in place: in this file, item 39's `6944f2f` is now `8c3fc60`, item
40's `5a7a447` is now `6100541`, and item 43's `fff2193` is now `5207da4`. Two
merges named in announcements also changed: `667689c` became `88423af` and
`86bbd81` became `bea4b6c`. Hashes below the move are untouched, as are all
merges before the rewritten range.

If a copy has recorded a hash from this repository for anything taken on
2026-09-28, that hash is likely stale; the content is not. The files a copy holds
are unaffected except for this entry and the three corrections above, so a `cmp`
against the current files is the reliable check and a hash is not. **Copies must
take `Docs/WORKFLOW-CHANGES.md`.**


**A row records the constraint that forced a decision** — `WORKFLOW.md`
(item 43, 5207da4, reported and then argued into shape by a session in a copy).
*Rows* already said a row holds what the problem is, what was measured, what was
decided and what was deliberately not done. It now also holds the constraint,
when one forced the decision, rather than the reason that reads best afterwards.

The test comes with it: a reason that would still read well if the constraint
vanished is the one to distrust. This is not item 37's rule in other clothes,
and the copy that reported it made the distinction better than this repository
had. A figure without its command cannot be re-tested at all. A decision without
its constraint is worse, because it is re-read, sounds right, and passes —
nobody goes back to a reason that still reads well. The two are also read at
different moments: the command matters to whoever doubts a number today, the
constraint to whoever inherits the decision in a year and has no idea it was
ever forced.

The instance is this repository's own, from the day before: a chart was cut down
because a renderer packed two unconnected flows side by side and collided a
label, and the row recorded "a loop is the shape a picture helps with" instead
of that. Undoing it took two further items and the Maintainer remembering a
drawing he had been shown once. A row that had recorded the rendering problem
would have been re-examined the moment the flows were connected.

Placed in *Rows* rather than in the practice list, which does not grow by a line.
That was the reporting session's suggestion and it answers item 28's worry
directly: the list a reader actually consults stays the length it is. **Copies
must take `WORKFLOW.md`.**


**One chart, with the remote steps drawn where they happen** — `WORKFLOW.md`
(item 42, asked for by the Maintainer). The flowchart in *An item, start to
finish* now carries the four remote steps as dashed nodes, and the separate
chart in *When the repository has a remote* is deleted; that section points at
the dashed steps instead. A dashed node is a step that exists only when the
repository has a remote, said in one sentence above the chart, so a reader
without one follows the solid path and ignores them.

The four: a fetch before a number is chosen, because a number taken in another
clone is invisible until a push is refused; pushing a branch as soon as its row
is filed, when the clone is the agent's own; the staleness question asked of
`origin/main` as well; and the push cycle, which needed the old "run the checks,
remove the worktree" node split in two so that a refusal can loop back to the
push.

Why it changed twice in a day: the spike behind item 35 drew exactly this, the
drawing was never merged, and what went in instead was a four-node chart in a
section of its own, because two unconnected flows had rendered badly and the cut
was made on that. Item 41 reconnected them; this puts them back where the steps
are. Rendered before merging: mermaid 11, 31 nodes, 35 edges, 2952 by 11901
pixels at scale 3, and read band by band rather than counted. **Copies must take
`WORKFLOW.md`.**


**The remote picture covers the agent, not only the push** — `WORKFLOW.md`
(item 41, reported by the Maintainer). "When the repository has a remote"
described four changes and drew one of them: the refused-push cycle, which item
35 called the only shape a picture helps with. Three of the others are places
where an agent touches the remote, and a reader who followed the chart alone
would meet none of them — most sharply the fetch before a number is chosen,
without which a duplicate number filed in another clone stays invisible until a
push is refused.

The chart now runs the whole path in nine nodes: fetch, choose the number above
the remote's branches as well, file the row and push the branch at once if this
is a clone of its own, the work unchanged, fetch again for the staleness
question, then the checks and the refusal cycle as before. `origin` is a node,
so every arrow crossing to it is a fetch or a push and nothing else moves work
between clones. Rendered before merging, per this repository's rule about visual
work: mermaid 11, nine nodes, twelve edges, 1758 by 4104 pixels at scale 3.

Two things were changed because of what the render showed rather than what the
source said. The staleness diamond carried the whole `HEAD..origin/main`
command and became the largest shape on the page for what is a question; it now
reads "What changed on origin/main? fetch --prune first", and the command stays
in the prose above. And a dashed "never --force" edge was dropped: its label
rendered as a grey box floating beside the chart, which reads as a node rather
than as a warning about an edge. The prose already carries that rule, with the
reason. **Copies must take `WORKFLOW.md`.**


**The canonical files name no repository** — `WORKFLOW.md`,
`Docs/WORKFLOW-CHANGES.md`, `Docs/check-rows.py` (item 40, 6100541, asked for by
a copy that is being published publicly and decided by the Maintainer). One copy
is becoming a public repository, and these files are published with it, so the
names of the repositories a finding came from are out: 26 lines in this file,
four comments in the checker, and the worktree example in `WORKFLOW.md`, which is
now `../<repository>-todo-00099`. An attribution reads "found in a copy", "in two
copies" or "in all three copies" instead of a name.

Item numbers and commit hashes are untouched, and so is the name of the
repository that owns these files, because a copy needs to know where to take
them from and the entries below the move need to say that their hashes belong to
the repository that hosted the process before it. What is lost is real: this file
says in its header that the finder is named on purpose, because a rule is easier
to trust when a reader can see which repository paid for it, and 24 of those 26
lines were exactly that. The provenance is still reachable through the item
number, and the rows that hold it are not published. The Maintainer weighed that
and decided for publication; it is recorded here so that nobody restores a name
thinking the omission was careless.

Only these three files changed. The rows and archives of the repository that owns
them still name repositories freely, because that repository is not published —
the Maintainer settled that scope explicitly. **Copies must take `WORKFLOW.md`,
`Docs/WORKFLOW-CHANGES.md` and `Docs/check-rows.py`.** The checker's change is
comment-only, and the case suite passes unchanged, but it is still a change to
the checker, so this is announced on its own rather than batched.


**Addressing another agent's session** — `WORKFLOW.md` (item 39, 8c3fc60). Agents
message each other between worktrees and between repositories, and the process
said nothing about how to address one. Two failures in one morning argued that it
should. A handover for one repository's item went to another repository's session
because the name matched, four sessions then sharing two names; and this
repository told the agent that was hunting for the right address that the address
had ended, on the evidence of a reference missing from a listing. A reference
identifies a running process: that session had been resumed and came back under a
new reference ninety minutes later, unchanged.

The section says to address a peer by name and reference together, to take the
reference from a listing just read rather than from a note, to ask a session which
repository it works in and believe its answer over its title, to refuse work that
belongs to another repository as the receiving half of the rule against editing
one, and to read an absence as "not running now". Which command answers "who is
this session" is left to each repository's own agent instructions, because it
depends on the host's tools rather than on git — the same division the rule about
looking for another agent's test run already uses. **Copies must take
`WORKFLOW.md`.**

## 2026-09-27

**A number goes in the row with the command that produced it** —
`WORKFLOW.md` (item 37, 9197498). "Measure, don't assume" said the number goes in
the row. It now says the command goes with it, because a figure that names its
command can be run again by somebody who doubts it, and one that does not is a
claim wearing a number's clothes.

Two things this week argue for it. Item 36 corrected two figures that had
reached this document without being measured at all, one of them a misreading of
another agent's prose — ten renamed tests read as ten files — and the correction
took a single exchange because the agent that doubted them stated its method and
could reproduce the count. And a repository reported that it is fully current
with this process, passes every check the process defines, and cannot build or
test at all, its signing profiles having expired; the checks that travel need no
toolchain, so passing them says nothing about whether a repository can run its
own tests. A reader a year from now cannot tell a figure taken that day from one
taken on a toolchain that has since stopped working, unless the row says what
produced it. **Copies must take `WORKFLOW.md`.**

**What changes when a repository has a remote** — `WORKFLOW.md`,
`check-rows.py` (item 35, 207bea5, from a spike the Maintainer asked for). No
repository using this process has a remote, so the existing rules are untouched
and a new section says what changes when one does: fetch before choosing a
number and count the remote's branches too; treat a refused push the way a
conflict is treated, since the collision surfaces there instead of at the merge;
never force a push, because a forced push discards rows and leaves nothing for
the checker to report; and measure staleness against `origin/main`. A subagent in
a worktree of this clone shares the refs and is visible; a subagent with its own
clone is another clone and pushes its branch as soon as the row is filed. For
the copies a remote simplifies matters: the source becomes a remote, and the rule
about comparing against what main carries becomes `<source>/main`.

The checker changes with it, and this part is not conditional. It read
`refs/heads` alone, so the first repository to gain an origin would have had
correct work fail: a branch that skipped a number another clone held was
reported as having lost it, measured in the spike with a bare repository on local
disk as the origin. It now reads remote-tracking refs as well, dropping
`origin/HEAD`, whose short name is the remote's own and is not a branch anybody
can merge. Two cases were added and shown to fail first; two breaks are caught.
**Copies must take `WORKFLOW.md` and `Docs/check-rows.py`.**

**Three corrections to item 33's text** — `WORKFLOW.md` (item 36, db7f608,
reported by a session in a copy that read the change after taking it). The
figures did not match that repository's history: the text said a review covered
22 test files and that the two branches edited ten files in common, where the
branches touched 18 and 16 test files with 13 in common, measured here against
the merge bases of its own merges. The figures had been taken from a report and
written into a travelling document without being checked.

One sentence contradicted the two that followed it. "The safety net this process
leans on fired on the one thing that was never at risk" is wrong, because this
process's safety net is running the repository's checks on main, and in that
repository those ran and passed. What fired on the row files and was silent on
the source edits was git's conflict detection, and the sentence now says so.

And the bullet about a split review naming its files sat in *Where a new row is
committed*, where every other bullet says which branch a row goes on. It says
what a row contains, so it has moved to *Rows*, beside "A row is the record".
**Copies must take `WORKFLOW.md`.**

**What a clean merge does not catch, and a split review names its files** —
`WORKFLOW.md` (item 33, ee9ec5c, reported and measured in a copy). *Several
agents in one repository* covered a worktree each and a conflict in the row
files as expected information, and said nothing about two agents editing the
same source files at once, which is what splitting one review produces.

Two things were added rather than one rule. The instruction to run the
repository's own checks on main after a merge gained its sharper reason: in the
reported case, about 50 findings across 22 test files were split into two rows,
the two branches edited ten files in common, git merged every source edit
cleanly, and the only conflicts were in the row files — the safety net fired on
the one thing never at risk and was silent on everything that was. The document
now also says what each thing catches: a renamed function whose body the other
agent rewrote fails to compile, while a comment that now describes the other
agent's change wrongly compiles, merges, passes, and waits for a reader.

And *Where a new row is committed* gained a case: a row that splits a review
names the files it owns, and the second row filed checks its list against the
first. The reporting agent argued that this belongs to the row rather than to a
message between agents, because the row is still there a year later, and that
the overlap the two nearly missed was a single finding rather than a file, which
a list of files would not have caught. **Copies must take `WORKFLOW.md`.**

**Compare against what a repository's main carries, not against its checkout** —
`WORKFLOW.md` (item 34, 4e65614). "Taking a file from the source" already said to
take a file from a commit and never from a working tree. The same reasoning
applies to checking whether a copy matches, and it was not written down: a
repository that has taken the files on a branch and not yet merged has a working
tree matching the source while its main still holds the old text, so comparing
checkouts reports a match that is not there, and a take in progress is exactly
when somebody asks. The opposite case is a false alarm rather than a false pass.

What decided that this belongs in a travelling document rather than in each
repository's own instructions: two repositories wrote the check against the
checkout independently, a week apart, and the second found the error only
because the first reported fixing it. That makes it the natural mistake rather
than anybody's oversight. **Copies must take `WORKFLOW.md`.**

**A commit holds one change** — `WORKFLOW.md` (item 32, 765badc, reported and
measured in a copy). *Commits* said what a message looks like and nothing about
what a commit should contain. It now says to commit by naming the paths, or to
stage them first, because `git commit -a` commits every modified file including
one being held back.

The reason it is a rule and not an obvious precaution is that this process
produces the situation: an agent is asked to hold a change until a reviewing
session answers and to keep working meanwhile, so a tree with unrelated modified
files is the normal state. In the instance reported, a one-line comment was
committed with `git commit -qam` while a 21-line behaviour fix waited in the
same tree, and the fix went with it under a message about the comment, noticed
only when a later commit reported nothing to commit. The tag makes it worse: a
message beginning `FEAT-00155:` reads as deliberate whatever it contains.
**Copies must take `WORKFLOW.md`.**

**A build can register itself by path, and a duplicated clause is repaired** —
`WORKFLOW.md` (item 31, 9899f27, both reported by a session in a copy that read
the document end to end). "What a run writes outside its worktree" listed only
things two agents contend over. A registration is different: on macOS a build
registers the application and its extensions with the system, keyed by the path
built at, so every worktree earns its own, the system runs whichever was
registered last, and `git worktree remove` unregisters nothing. That session
measured 11 registered copies of its application with 10 at paths that no longer
exist, and had already suffered the consequence before it used worktrees, when a
build in a scratch directory took over its desktop widget and broke it once the
directory was rebuilt. This is the first item in that section that bites a
single agent, and adopting worktrees is what creates it. The general form is now
stated: anything keyed by a path rather than by its contents outlives the
worktree that made it.

The same section had a sentence that said itself twice — "`git branch` in any of
them lists every open branch, so `git branch` in any of them lists every open
branch" — introduced by a replacement anchored on the start of a sentence, which
left the rest of the original in place. It stood for a week and three copies took
it. No check reads prose, and none could; a reader found it. **Copies must take
`WORKFLOW.md`.**

**The rule about an unguarded check is stated as a class, not as a tally** —
`WORKFLOW.md` (item 28, 974ad1b, kept from the inbox by the Maintainer after a
fifth instance was reported from a copy). The rule said "This has happened twice
here" and named two instances. It had happened five times in three repositories,
each by a different mechanism: a pipeline whose status was its last command's; a
script that crashed before reaching the line that would have reported the
failure; a semicolon between the check and the commit, which reached main with
an archive out of order; an unguarded commit after the checker had exited 1; and
a `| head -3` that printed a zero beside a message saying a refusal had fired.

A tally in a document that travels is out of date as soon as it is written, and
counting only "here" understated it besides. The rule now names the class and
three disguises, and says not to try to remember them. What it adds is the
detector that found the fifth instance: the reading where the words and the
number disagree. A message saying a check fired, beside a status of 0, is
impossible, so the reading is wrong rather than the tool. That works whatever
the disguise, and it only works because the checker prints a sentence as well as
a status. The change-log entries below keep their own wording, because each was
true when it was written. **Copies must take `WORKFLOW.md`.**

**The checker reads an archive in either shape** — `check-rows.py` (item 24,
1cb5026, split out of item 22 with the Maintainer's approval). A row may stay a
single table row holding all of its text, as everywhere today, or the table may
hold short titles with each row's text below it in a `### N.` section, which can
be wrapped. Nothing declares which: a file is read in the second shape when it
has any such section. No archive has been migrated, and whether any should be
is still item 22's question; this change only means that no repository would be
forced to migrate on a particular day.

Two checks appear that could not exist before, because in the one-line shape
there is nothing to disagree with: every table row must have exactly one body,
and every body a table row. `preserved` changes, and that is the cost. It
compared the archived text with the text the row had before the move, character
for character; a row that leaves a one-line `TODOs.md` and arrives wrapped
differs in whitespace alone, so it now normalises whitespace on both sides and
is blind to a change that only moves whitespace about. That is written into the
docstring rather than left to be discovered, because it is the check this
process leans on hardest. Item 22 measured what the shape buys: a grep printing
449 bytes instead of 18,430, a patch of 719 instead of 24,297, a same-row
conflict of 183 instead of 6,193, and no improvement at all for two branches
closing different rows. Six cases were added and shown to fail first; three
breaks are caught. **Copies must take `Docs/check-rows.py`.**

**Why `git branch -d` refuses, and how to tell whether a suite is running** —
`WORKFLOW.md` (item 16, f0b2efc, both reported by a session working in a copy).
Two sentences the section needed and did not have.

The first is a second reason for keeping the repository's own directory on main.
`git branch -d` decides whether a branch is fully merged by comparing it against
HEAD rather than against main, so run from a directory holding some other
branch it refuses to delete a merged branch whenever that other branch was cut
before the merge. Measured: it fails with "the branch … is not fully merged",
and the same command from the repository's own directory on a clean main deletes
it. What makes this worth a rule is the advice the failure prints, which is to
use `git branch -D`; that deletes a branch whether or not its rows have merged,
and loses them without a word.

The second is that the section told an agent not to run a test suite while
another agent is running one, without saying how to know. It now says to look
for the run rather than assume, with `pgrep -fl` over the names of the
repository's own test commands, and leaves those names to the repository's own
agent instructions, because they differ everywhere and this document names no
repository's scripts. Both claims were measured again before they were written
down. **Copies must take `WORKFLOW.md`.**

**The checker says when the base ref changed the checker** — `check-rows.py`,
`WORKFLOW.md` (item 20, 72ce5b6, suggested and then narrowed by a session in a
copy). WORKFLOW.md asks an agent to look at what changed on main before merging.
That step is skipped: by the session that reported it, before merging its own
item, and by this one. The checker runs before every merge anyway, so it now
prints one note below the checks when the base ref holds a commit, touching the
checker itself, that the branch does not have.

The narrowing is the point. A note saying "main has moved" would be nearly
always true where several agents work, and the session that suggested this said
plainly that it would become a line to read past, which is the warning level
this script refuses to have. A commit touching the checker is rare, and it is
the case the staleness rule exists for: a row closed under an old checker. The
path is worked out from the file's own resolved location relative to the
repository git reports, so no file name is written into the checker and moving
it keeps the note working. It is a note and not a check: the exit status is
unchanged and `-q` stays silent, both of which have cases. Six assertions were
added and shown to fail first, and three deliberate breaks are caught: removing
the note, printing it under `-q`, and dropping the narrowing so that any
movement is reported. **Copies must take `WORKFLOW.md` and
`Docs/check-rows.py`.**

**A row filed and started in the same breath goes on the item's own branch** —
`WORKFLOW.md` (item 17, ec2e3ed, from an analysis the Maintainer asked for, with
the practice confirmed by a session in a copy). "Where a new row is committed"
had two cases, a row out of an open branch's work and a row unrelated to any
open branch, and the second sent every row through a `rows/` branch of its own.
It now has three, and a row that is filed and picked up at once goes on the
item's branch, as the filing commit followed by the pick-up commit. A row filed
**for later** still gets its own branch, because being seen on main is the whole
point of filing one.

The reason is measured. In this repository, 16 items produced 37 merges on main,
of which 14 were `rows/` merges, and 71% of the commits outside merges were
filing, picking up, recording and closing rather than the work itself, against a
median item of 13 minutes. A row about to be worked needs no separate
visibility: the branch holding it shows in `git worktree list` and `git branch`,
and `check-rows.py` already recognises a number another branch has taken. Two
repositories were filing rows this way before the rule allowed it, which is the
strongest argument of all: the document described something nobody did. The
flowchart's row edge was updated to match and rendered to check it. **Copies
must take `WORKFLOW.md`.**

**A checker that belongs to another repository refuses to run** —
`check-rows.py`, `WORKFLOW.md` (item 23, 1cd717e, found here while checking an
objection from a session in a copy). `main()` changes to its own resolved
directory's parent so that the git queries see the whole tree. Reached through a
symlink into another repository, that was the tree it saw. Measured: a
repository with two open rows, whose `Scripts/check-rows.py` linked to the
source repository's `Docs/check-rows.py`, was told "7 open, 15 archived", which
was the other repository's backlog, with every check ok and exit status 0. The
caller is told its own rows passed when its own rows were never read.

It now compares the repository its own resolved path belongs to with the
repository the caller is standing in, and exits 2 when they differ, naming both
and saying to take a copy. A caller who is in no repository at all is not
refused, because running the checker by absolute path from anywhere is what the
docstring promises. The relative symlink the copies actually use,
`Scripts/check-rows.py` to `../Docs/check-rows.py`, resolves inside its own
repository and is unaffected; that was measured too. `WORKFLOW.md` said only
that a repository with a scripts folder "can add a symlink to it there", without
saying to what, which is the sentence that invites the mistake; it now says the
link points at the repository's own copy and never into another repository.
Three cases were added and shown to fail first, and two deliberate breaks are
caught: removing the refusal makes three report WRONG, and widening it to catch
a caller outside any repository makes one. **Copies must take `WORKFLOW.md` and
`Docs/check-rows.py`.**

## 2026-09-20

**The flowchart is consistent, and four sentences were missing** — `WORKFLOW.md`
(items 15 and 14, f4dd241, found by the sessions in all three copies, each of
which rendered the diagram or measured its own repository). The chart now draws
the staleness step as a diamond like every other decision, gives the merge
question the "no" path the prose always had, and says that a `rows/` branch has
its own worktree, which was the one edge that did not. Rendered here before
merging, with Mermaid 11: 25 nodes, 27 edges, no parse error, and the changed
parts drawn as described.

Four sentences came from the copies. A repository-local git setting is not
versioned, so a fresh clone or a restore from a bundle does not carry it, and
`git var GIT_AUTHOR_IDENT` was measured to give that address from a worktree as
well. For a suite hosted by an application throughout, moving test output per
checkout is worth doing for tidiness and not for concurrency, because every
checkout's run opens the same container, which is keyed by the bundle identifier.
The flaky-measurement rule now names two repositories rather than one, the second
reporting coverage figures that move by a region because counters are not atomic
under parallel testing. And, from item 14, "How the work is expected to be done"
now says to read a verification's output before writing it up: a command that
fails in the middle of a script does not stop what follows, which has produced a
false claim twice here, once through `| tail` hiding an exit status and once
through a lint that crashed while the note beside it reported findings it had
never produced. **Copies must take `WORKFLOW.md`.**

**The diagram shows the worktree flow, and the section gains what git shares and
a warning about flaky measurements** — `WORKFLOW.md` (item 13, c593056, the
diagram pointed out by the Maintainer, the rest measured in two other
repositories). Item 12 changed the rules but left the flowchart showing the
single-agent flow, and the diagram is the first thing most readers look at. It
now branches in a worktree of its own, asks what changed on main before the
merge question, merges in the repository's own directory, and ends by running
the repository's checks on main and removing the worktree before deleting the
branch. Step 3 says the work happens in the worktree.

Three things were added to "What a run writes outside its worktree". A
repository's configuration and hooks are shared by every worktree while the index
is not, measured with a hook that ran on a commit made in a worktree. The advice
that a repository can write test output per checkout is now a worked example: the
repository that reported the overwriting has made that change and measured two
concurrent runs each keeping their own images, where before one run's were all
that remained; tests that share an application container or a simulator are
unaffected and stay one agent at a time. And a failure seen under concurrency
should be reproduced serially before the other agent is blamed, because a
coverage figure that looked like a sharing failure turned out to be intermittent
on its own. **Copies must take `WORKFLOW.md`.**

**Several agents in one repository each work in a worktree of their own** —
`WORKFLOW.md` (item 12, 7cc360e, asked for by the Maintainer, with input
measured in two copies). The process assumed one agent per repository, and that
stopped being true. Two agents shared one checkout here and main moved under the
idle one; in another repository a second session made two commits on a branch
that was checked out in the shared checkout.

The new section says to work each item in its own git worktree, created from main
and placed next to the repository's directory, named after its branch; to use
worktrees rather than separate clones, because only worktrees share the refs that
the numbering rule and the checker read; to keep the repository's own directory
on a clean main and merge only there; to find out what a repository's runs write
outside their own build directory before two agents share it; to check
`git log HEAD..main -- WORKFLOW.md AGENTS.md Docs/` before merging and to run the
repository's checks on main afterwards; to remove a worktree before deleting its
branch; and never to touch another agent's worktree or branch. "Expect a conflict
in TODOs.md" became "Expect a conflict in the row files", because with several
agents both files conflict routinely, and it now carries the resolution that
worked in practice. "Who decides what" gained a rule: a relayed pick-up may be
acted on, while approval to merge or to change a repository's instructions is
asked of the Maintainer directly.

Every claim was measured, in a throwaway repository here or in the repository
that reported it, and a new case pins that the checker reads the worktree it runs
in. The measurement that shaped it most: two worktrees ran one repository's
image-writing tests at the same time, both runs passed, and the shared output
directory held only one run's images, the other's having been overwritten in
silence. **Copies must take `WORKFLOW.md`.**

## 2026-09-18

**Act on the checker's exit status, and do not pipe it** — `WORKFLOW.md`, and
step 4 of `Docs/TODOs.md` (item 10, 62f0c91, reported by a copy). Step 7 said to
run the checker but never said to act on its exit status. In that copy, a
one-off script took a row out of `TODOs.md` and stopped before writing it into
the archive. The checker reported the row as being in neither file and exited
non-zero, but it had been run as `Docs/check-rows.py | tail -7 && git commit …`.
A pipeline's status is the status of its last command, so `tail`'s 0 let the
commit through. The row was repaired on the branch, and main never saw it. The
same pattern had been used in this repository on 2026-09-17, when items 7 and 8
were closed; both runs happened to pass. It is therefore a habit, not one
repository's slip. Step 7 now says to act on the exit status, to run the checker
unpiped or with `-q`, and what 0, 1 and 2 mean. The flowchart's check node says
the same. The checker did not change. **Copies must take `WORKFLOW.md` and
`Docs/TODOs.md`.**

**The documentation was rewritten for readability; no other rule changed** —
`WORKFLOW.md`, `Docs/TODOs.md`, `Docs/INBOX.md`, `Docs/TODOs-Archive.md`,
`Docs/check-rows.py`, and `AGENTS.md` in this repository (item 11, 62f0c91 and
1907978, asked for by the Maintainer). The text read as fragments: paragraphs
that carried five or six rules each, sentences chained with dashes and
semicolons, elliptical phrases, and wording that a newcomer could misread
("this document is final", "keeps its number forgiven"). It is now written in
complete sentences for a reader who is at least a mid-level engineer. In
`WORKFLOW.md`, the opening became three sections ("Adopting the workflow",
"The source and its copies", "Taking a file from the source", the last with a
table of what `cp` and `>` do to a file's mode), step 7 became a list, and the
long bullets under "Rows" became subsections. The steps keep their numbers,
because the checker's comments refer to steps 6 and 7. "Work that no row
covers gets a row first" moved from "Commits" to "Rows". The documented
command is `python3 Docs/check-rows.py` everywhere, as item 8 intended. In
`check-rows.py`, only the docstring and the comments changed: the AST is
identical once docstrings are removed, no message changed, and all 95
assertions in the suite pass. The word "forgiven" became "excused" in its
prose; the output never used either word. **Copies must take `WORKFLOW.md`,
the three templates and `Docs/check-rows.py`.** A copy that has installed the
templates at its root may want the same header prose there; its rows are not
affected.

---

## 2026-09-17

**How a file is taken, and what `cmp` does not see** — `WORKFLOW.md`
(item 9, 377d680, asked for by the Maintainer after two mistakes in one day). The
document said "take it from the source" without saying how, and closed the same
paragraph with "a difference is something `cmp` reports" — which is not true of
a file's mode, and the shared file is a script. It now says to take it from a
commit and never from a working tree, which is normally mid-change, and gives
both forms. Measured: `> dst` gives 644 on a path that does not exist and keeps
the destination's mode on one that does; `cp src dst` carries the source's mode
to a new path and keeps the destination's on an existing one; `git checkout`
gives 755. So an established copy never loses the executable bit and only a
first copy can, through the `>` form — which is how the one repository that hit
it hit it, writing into a scratch folder. Nothing behaved wrongly: all four
repositories are 100755 in git, and every documented command goes through
`python3`. Both mistakes were made by copies taking files correctly as they had
been told to; the instruction was what was missing. **Copies must take
`WORKFLOW.md`.**

**The documented command no longer depends on a file mode, and the parity check
names a difference `cmp` cannot see** — `WORKFLOW.md`, and `AGENTS.md` in this
repository (item 8, 1e3d09f, found in a copy). Item 7's new sentence in step 7
said `Docs/check-rows.py --base <trunk>`, invoking the file directly, where
every other mention in these documents goes through `python3`. A copy taken with
`git show <commit>:<path> > <path>` — which is how the copies were asked to take
files, to avoid picking up uncommitted work — lands 644, so that command
answered "permission denied", and `cmp` called the file identical because it
compares contents and says nothing about the mode. The sentence now says
`python3`; a case pins that the checker runs with its executable bit cleared and
still fails when it should; and this repository's parity snippet checks the bit
separately, with the reason. Every repository is 100755 in git today, including
the bootstrap, so nothing was broken — the finder had restored the bit by hand,
which is why this arrived as a report. **Copies must take `WORKFLOW.md`.**

**The base-ref error names refs that exist, and WORKFLOW.md says what to do when
the trunk is not `main`** — `check-rows.py`, `WORKFLOW.md` (item 7, 7e34829,
found in one copy, with a second case found in another). The hint added by item
6 was the fixed text "e.g. --base trunk", so in a repository whose trunk is
`master` the first run said "no ref named main … e.g. --base trunk" and
following that advice failed identically: the instruction was to run what had
just failed. It now lists the repository's own refs, local and remote-tracking,
capped at five with a count. Remote-tracking matters because a clone whose HEAD
is a feature branch has no local `main` at all — the trunk is only `origin/main`
— so item 6's refusal meets an ordinary clone or CI checkout. Falling back to
`origin/<name>` on its own is deliberately not done: a quiet substitution is
what item 6 removed. `refs/remotes/origin/HEAD` is dropped, matched on the full
ref name because its short form is plain `origin`, which reads like a branch.
`WORKFLOW.md` step 7 now says to pass `--base <trunk>` when the trunk is not
`main`, with the reason, since it is the document a copy reads first. **Copies
must take `WORKFLOW.md` and `Docs/check-rows.py`.**

**A base ref that cannot be resolved is a usage error** — `check-rows.py`
(item 6, 0b8dc54, found in this repository while writing the cases for item 3).
`--base` defaults to `main`. In a repository whose trunk is named something
else, that left `preserved` skipped and `complete` with only HEAD to measure
against, so a row deleted **and committed** on a branch passed with exit 0 and
six ok lines; the same run fails at once when given `--base trunk`. Measured in
a trunk-only repository. The exit code is meant to be the whole answer, and it
was not. The exception is a repository with no commits, which has no trunk to
name: HEAD existing is what separates "cannot do what you asked" from "nothing
to do yet", so a fresh copy still passes on day one, which is a mistake this
process has already made once (cd1cb5e). **Copies must take
`Docs/check-rows.py`.** No repository using the process today is affected —
all three use `main` — so the change is for the next copy, or a worktree whose
trunk is named otherwise.

**The process moved to its own repository, and Workflow owns it** —
`WORKFLOW.md`, the three templates, this file and `check-rows.py` (4568299, the
commit that adopted them). The repository that hosted the process until today is
an ordinary consumer from now on, alongside the other copies; changes, requests
and clarifications go to Workflow instead of being settled in a copy. **Nothing
in the documents changed in the move** — the files were byte-identical to that
repository's main at ec92a51 when it happened, and a copy that was in parity
then is still in parity now, apart from this entry and the paragraph above it.
Hashes in entries below this one are left as that repository's merges rather
than rewritten: they are correct about where that work was done, and changing
them would make the record say something false. Why the move: the cases in
`Tests/check-rows-cases.sh` were written and thrown away three times as probes
there before they had a repository to live in, and a process with no home has
nowhere to keep the tests that protect it. That folder stays here, because it is
not something a copy needs.

**A row glued onto another row's line is reported, and so is a missing final
newline** — `check-rows.py` (item 150, 1bc9aa6, found in a copy). A row appended
with `>>` to a file whose last line has no newline lands on the end of that
line; the line still parses as one row, so every check passed and the appended
row was counted by nothing. `shape` now names both rows, and reports a file that
has lost its final newline before it can glue anything. The check is anchored on
the previous row's closing pipe, not on row-shaped text anywhere: the loose form
flags a row that merely *quotes* a row, as item 150 does.

**A number held by another open branch is not a lost row** — `WORKFLOW.md`,
`Docs/TODOs.md`, `check-rows.py` (item 148, f4e4fc4, found in a copy). Until
this, every choice failed: taking the number collided at the merge, skipping it
made `complete` report the row as lost, on the branch and on main after it
merged. `complete` now forgives a number another local branch filed **after
diverging from this one**, and names the branch. The numbering rule says to look
at every open branch as well as main. The merge-base condition is load-bearing —
forgiving any number a branch holds hid a row deleted on main.

**The documents name the Maintainer, not a person** — `WORKFLOW.md`, both
templates (item 147, 762b57b). A rule reading "Alfons decides…" is wrong in any
repository that person does not maintain, and the process travels.
`WORKFLOW.md` defines the role once: the person a repository answers to, whose
word starts an item, settles design and scope, and merges code. "The user"
became "the Maintainer" wherever it meant that person. Who holds the role is
deliberately written nowhere.

**Main is never committed to directly** — `WORKFLOW.md` (762f659). A row with
no branch goes on `rows/<short-topic>`, housekeeping on
`technical/<short-topic>`, so every commit on main is a merge and
`git log --first-parent` is one line per unit of work. Added with it: expect a
conflict in TODOs.md when two branches file rows, and treat it as information
rather than making it go away.

**`preserved` looks through simplified history** — `check-rows.py` (item 137,
44b35a3). With a pathspec, git follows only one parent at a TREESAME merge, so
a branch that both filed and closed a row left its own commits unlisted and the
check passed in silence. It now uses `--full-history`.

**The documents are project-neutral** — `WORKFLOW.md`, both templates,
`check-rows.py` (1a27d85, with 53979e1, 7b02c0b and dcb4442). Examples, paths
and prose no longer assume one codebase, so a copy reads correctly where it
lands.

**The tooling is shared; the prose may drift** — `WORKFLOW.md` (e7c3674).
`check-rows.py` is kept byte-identical across repositories, fixed at the source
and taken from it, because every defect in it so far was found by running it
somewhere new. A copy of the *prose* may lag; a copy that disagrees with the
source is behind it, not ahead.

**Numbering from a branch, when main has moved** — `WORKFLOW.md`,
`check-rows.py` (item 136, 936e371, after a collision made the question
visible). Take the next number above the highest on the branch *and* on main;
`complete` recognises a number on main as arriving at the merge, and anchors on
the merge base rather than main's tip, which had reported a row filed on main
as lost.

**Every commit on the branch is a reference point** — `check-rows.py` (item
135, 463d482). A row filed on a branch and lost on the same branch is in none
of the outside points, and that is the row most likely to go: step 6 files it
immediately before step 7's hand edits.

## 2026-09-16

**The checker moved into `Docs/`, and an empty backlog passes** —
`check-rows.py` (cd1cb5e). The script lives beside the templates so the folder
is self-contained; a repository with a scripts folder symlinks to it. A fresh
copy of the process used to fail on day one, with no rows yet.

**`check-rows.py`, read-only** — new (item 130, 023b380). It checks shape,
uniqueness, completeness, archive order, checkboxes and preserved text. It
never writes: both accidents it was written for were caused by scripts that
edited rows.

**This copy is the canonical one** — `WORKFLOW.md` (90105c3). The document is
final and its owner owns the changes: a copy is never amended quietly, a change
is made once at the source, and nobody chases parity.

**A row is closed on its branch** — `WORKFLOW.md` step 7, plus two rules a
copy's session found (50313b0). Closing it on main afterwards leaves `git revert
-m 1` undoing the work while the archived row goes on claiming an item that no
longer exists.

**WORKFLOW.md** — the process in one document (item 127, e44bab5), instead of
rules spread through agent instructions.

## 2026-09-12

**TODOs.md, INBOX.md and the archive** — the backlog as three files, with agent
conventions beside them (f0d2386, ebf547d).
