## How docs are made: every file that builds this site, shown whole and read when the site is built.
import nimib
import site, blocks, toc, source

initPage("making", "How docs are made")

nbText: """
# How docs are <em>made</em>
"""

nbLede: """
Every page of this site is a [nimib](https://github.com/pietroppeter/nimib) file: Nim code and
Markdown, run when the site is built, so every output you see came from this commit of yammy.
Each page ends with its own source. This page shows the rest: everything else it takes, every
file whole, read from the repository when the site is built.
"""

nbTldr """
- One program builds the whole site: `docs/build.nim` imports every page, so the code is compiled
  once and each page is written when its module runs.
- The pages share a header, a style and a few blocks (`docs/lib/`); highlighting, the contents and
  the source walks are done at build time, so a page needs no script from a CDN.
- GitHub Actions builds the site on every pull request and deploys it from `master`. No HTML is
  committed.
"""

nbTocHere

nbText: """
## Building

`build.nim` is the whole build: importing a page runs it. `config.nims` puts the dependencies on
the path, and `deps.sh` fetches them, pinned. They are for the docs only: yammy has none.
`nim r -d:release -d:nimibQuiet docs/build.nim` after `sh docs/deps.sh`; it takes well under a minute.
"""

nbSourceToEnd("docs/build.nim")
nbSourceToEnd("docs/config.nims")
nbSourceToEnd("docs/deps.sh")

nbText: """
## Every page: `site.nim`

The list of pages (the menu, and the check in `build.nim`), the header and footer, and what each
page does first (`initPage`) and last (`finishPage`: its source, then the contents, the
highlighting and a description for search).
"""

nbSourceToEnd("docs/lib/site.nim")

nbText: """
## The blocks: `blocks.nim`

nimib's `nbText` and `nbCode` do most of the work. The rest is a few custom blocks: the lede, the
short version, the notes, YAML cards, folds, the cards of the home page, the live checker and the
form, and the source at the end of every page. Blocks write HTML with classes only.
"""

nbSourceToEnd("docs/lib/blocks.nim")

nbText: """
## The style: `style.nim`

Every colour and every rule is here, the candy theme included; pages have none of their own.
"""

nbSourceToEnd("docs/lib/style.nim")

nbText: """
## Contents: `toc.nim`

Each page gets a "Contents" list built from its headings after it is written, and a small
"↑ Contents" link on each heading, so the list cannot drift from the page.
"""

nbSourceToEnd("docs/lib/toc.nim")

nbText: """
## Highlighting: `highlight.nim`

`nbCode` is highlighted by nimib. Markdown fences and source blocks are highlighted here, at build
time: Nim with nimib's highlighter, YAML with a small one of its own.
"""

nbSourceToEnd("docs/lib/highlight.nim")

nbText: """
## Showing yammy's code: `source.nim`

[How it works](inside.html) walks every line of yammy, and this page every file of the docs:
both read the files when the site is built, and the build fails if a walk stops early.
"""

nbSourceToEnd("docs/lib/source.nim")

nbText: """
## Review mode

The **✎ Review** button under each title: select text, comment, and export the notes to paste in
a chat. It is tabelline's review mode, copied unchanged into `docs/review/`:
"""

nbSourceToEnd("docs/review/README.md")

nbText: """
## On GitHub

The workflow checks that no HTML was committed, builds the site on every pull request, and
deploys it to GitHub Pages from `master`.
"""

nbSourceToEnd(".github/workflows/docs.yml")

checkWalked()

finishPage
