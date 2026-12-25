## Builds every page of the docs into docs/_site/: `nim r -d:release docs/build.nim` (after
## `sh docs/deps.sh`). Every page is a module (lib/site.nim lists them for the menu); importing them
## all makes one program, compiled once, and each page renders when its module is initialised.
{.warning[UnusedImport]: off.}
import index, dialect, errors, frontmatter, documents, types, js, compared, performance, nimony, inside, api, making, changelog
import std/strutils
import lib/site

static: # a page in the menu but not imported here would never be built
  for (slug, title) in pages:
    doAssert (" " & slug) in staticRead(currentSourcePath()), slug & ".nim is not imported"

echo "the site is in ", siteDir
