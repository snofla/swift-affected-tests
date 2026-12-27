# The tool in CI

`affected-tests --help ci` prints this: how the tool goes into a CI workflow, which runs select, the checkout, errors, and the reasons in the log. Through the plugin, `swift package affected-tests --help ci` prints the same. A test keeps this copy equal to what the tool prints.

```text
THE TOOL IN CI

Select on pull requests only. A push to the main branch, and a release, run every test: what the
tool can't see, such as a file a test reads that the map doesn't name, is caught there.

1. GIVE THE CHECKOUT ITS HISTORY
  --base origin/main compares with the merge base of HEAD and origin/main, so the clone needs both,
  and the history back to where they part. A shallow clone, such as actions/checkout's default of
  one commit, has neither, and the tool stops with an error.

2. CAPTURE THE ARGUMENTS, AND STOP ON AN ERROR
  Write the output to a file, stop when the tool fails, and read the file into an array, so that
  the regex isn't split into words and .* isn't expanded. Empty output means run every test, so
  an error that went unnoticed would read as run everything, and one in a process substitution,
  < <(…), does. Use --format args, the default: through the plugin, --format regex's exit status
  3, nothing to run, comes out as 1, the status of an error.

3. WRITE THE REASONS TO THE LOG IN A RUN OF THEIR OWN
  Through the plugin, SwiftPM shows what the tool writes on standard error, --explain's reasons
  included, on standard output, after the arguments: don't capture a run with --explain. Run the
  plugin again with --format explain for the log; it is built by then. The tool run directly
  writes --explain's reasons on standard error, and its output can be captured with them.

4. RUN THE TESTS
  swift test with the arguments: none runs every test, --filter <regex> the selected ones, and
  --skip .* none, after building the tests.

GITHUB ACTIONS
  on:
    pull_request:
    push:
      branches: [main]
  jobs:
    test:
      runs-on: ubuntu-24.04
      container: swift:6.2
      steps:
        - uses: actions/checkout@v4
          with:
            fetch-depth: 0            # the history back to the merge base
        - run: git config --global --add safe.directory "$GITHUB_WORKSPACE"
        - name: Test
          shell: bash
          env:
            EVENT: ${{ github.event_name }}
            BASE: ${{ github.base_ref }}
          run: |
            args=()
            if [[ "$EVENT" == pull_request ]]; then
              swift package affected-tests --base "origin/$BASE" > affected.txt || exit 1
              mapfile -t args < affected.txt
              swift package affected-tests --base "origin/$BASE" --format explain
            fi
            swift test "${args[@]}"

  In a container, git refuses a checkout that another user owns until safe.directory names it.

ANY OTHER CI, IN BASH 4 OR LATER
  git fetch origin main         # and enough history to reach the merge base
  swift package affected-tests --base origin/main > affected.txt || exit 1
  mapfile -t args < affected.txt
  swift package affected-tests --base origin/main --format explain
  swift test "${args[@]}"

  Where the CI gives the changed files instead, write them to a file, one per line, relative to
  the repository's top level, and pass --changed-files <file> instead of --base. In bash 3.2 or
  zsh, read the file with: args=(); while IFS= read -r line; do args+=("$line"); done < affected.txt

CHECKING THE SELECTION
  Keep the full run on the main branch. A test that fails there, after a pull request whose
  selected run passed, is one the selection missed: affected-tests --help cases says how to
  resolve the usual causes.

CHECKING THE PROJECT
  affected-tests --check exits with 4 when a dependency can't be told for sure, which runs whole
  every test target that depends on it, or when a path or an xcTestCases name of
  .affected-tests.json matches nothing, and lists them. As a step of its own on pull requests, it
  stops the one that brings one:
    swift package affected-tests --check
  Through the plugin, SwiftPM exits with 1 and names the 4. The plugin knows which package each
  product comes from, so only the tool run directly finds a product name that two local packages
  have.
```
