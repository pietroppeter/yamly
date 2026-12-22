## Builds every page of the docs into docs/_site/: `nim r docs/build.nim` (after `sh docs/deps.sh`).
## Each page is its own nimib program (lib/site.nim lists them), compiled and run in parallel.
import std/[os, osproc, strutils]
import lib/site

let docs = currentSourcePath().parentDir
var cmds: seq[string]
for (slug, title) in pages:
  # each page its own nimcache, so parallel compiles don't share one
  cmds.add "nim r -d:release -d:nimibQuiet --hints:off --nimcache:" &
    quoteShell(getTempDir() / "yammy-docs" / slug) & " " & quoteShell(docs / slug & ".nim")
var failed: seq[string]
let code = execProcesses(cmds, options = {poStdErrToStdOut, poParentStreams, poEvalCommand},
  afterRunEvent = proc(i: int, p: Process) =
    if p.peekExitCode != 0: failed.add pages[i][0]
    else: echo "built ", pages[i][0], ".html (", pages[i][1], ")")
if code != 0 or failed.len > 0:
  quit "failed: " & failed.join(", ")
echo "the site is in ", siteDir
