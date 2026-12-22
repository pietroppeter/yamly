## Builds every page of the docs into docs/_site/: `nim r docs/build.nim` (after `sh docs/deps.sh`).
## Each page is its own nimib program (lib/site.nim lists them), run one after the other.
import std/[os, osproc, strutils]
import lib/site

let docs = currentSourcePath().parentDir
var failed: seq[string]
for (slug, title) in pages:
  let cmd = "nim r -d:release -d:nimibQuiet --hints:off " & quoteShell(docs / slug & ".nim")
  echo "building ", slug, ".html (", title, ")"
  if execCmd(cmd) != 0:
    failed.add slug
if failed.len > 0:
  quit "failed: " & failed.join(", ")
echo "the site is in ", siteDir
