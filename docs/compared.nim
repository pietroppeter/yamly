## Compared: yammy next to NimYAML and openparser/yaml, on the same documents, from bench/compare.json.
import std/[json, os, strutils]
import nimib, tabelline, tabelline/nimib
import site, blocks, toc

initPage("compared", "Compared")

let cmp = parseFile(currentSourcePath().parentDir.parentDir / "bench" / "compare.json")
const libs = ["yammy", "NimYAML", "openparser"]

nbText: """
# <em>Compared</em>
"""

nbLede: """
Nim has two other YAML libraries that read straight into your types:
[NimYAML](https://github.com/flyx/NimYAML), all of YAML 1.2, and
[openparser/yaml](https://github.com/openpeeps/openparser), part of a family of parsers with the
same API. Here are the three side by side: what they accept, the same nine documents read by each,
and what each says about the same mistakes.
"""

nbTldr """
- **yammy** for files people write by hand (config, front matter, manifests): a dialect with the
  traps taken out, and errors that point at the mistake.
- **NimYAML** when you need all of YAML: anchors, tags, YAML written by other programs. Strict
  too: an unknown or missing key is an error.
- **openparser** if you already use it for JSON, XML or TOML. It is lenient: `yes` is true, the
  last of two equal keys wins, and a badly indented entry can disappear.
"""

nbTocHere

nbText: """
## At a glance
"""

proc glance(): Tabella =
  type Row = tuple[what, yammy, nimyaml, openparser: string]
  let rows: seq[Row] = @[
    ("YAML", "a dialect", "all of 1.2", "1.2"),
    ("anchors, tags", "an error", "yes", "yes"),
    ("`yes` into a bool", "an error", "an error", "`true`"),
    ("duplicate keys", "an error", "an error", "the last wins"),
    ("unknown keys", "skipped, or an error (strict)", "an error", "skipped"),
    ("missing keys", "the default", "an error", "the default"),
    ("several documents", "yes", "yes", "no API for it"),
    ("front matter", "yes", "no", "yes"),
    ("errors", "line, column, path, the line, a caret", "message and a line", "message"),
    ("dependencies", "none", "none", "several"),
    ("Nim", "≥ 1.6 (JS: ≥ 2), Nimony", "≥ 2.0", "≥ 2.2.10")]
  tabella(rows):
    optCssTheme()
    optRowStriping()
    colsLabel {"what": "", "yammy": "yammy", "nimyaml": "NimYAML", "openparser": "openparser"}
    fmtMarkdown cols("what", "yammy", "nimyaml", "openparser")

nbTable glance()

nbText: """
## Nine documents

The same nine documents, read into the same type by each library:
"""

nbCode:
  type Shop = object
    name: string
    code: string
    seats: int
    open: bool
    shipsTo: seq[string]

nbYaml("The document the nine start from; each changes one thing",
  "name: Corner Bakery\ncode: x\nseats: 8\nopen: false\nshipsTo: []\n")

proc nine(): Tabella =
  ## ✓ and what was read (only what differs from the base document), or ✗ and the error
  type Row = tuple[what, yammy, nimyaml, openparser: string]
  var rows: seq[Row]
  for c in cmp["cases"]:
    var cells: array[3, string]
    for i, lib in libs:
      let r = c["results"][lib]
      let text = r["text"].getStr.splitLines[0]
      cells[i] = if r["ok"].getBool: "✓ " & text else: "✗ " & (if text.len > 34: text[0 ..< 33] & "…" else: text)
    rows.add (c["what"].getStr, cells[0], cells[1], cells[2])
  tabella(rows):
    optCssTheme()
    optRowStriping()
    colsLabel {"what": "", "yammy": "yammy", "nimyaml": "NimYAML", "openparser": "openparser"}
    fmtMarkdown cols("what")

nbTable nine()

var docs = ""
for c in cmp["cases"]:
  docs.add "**" & c["what"].getStr & "**\n\n```yaml\n" & c["doc"].getStr & "```\n\n"
nbFold("The nine documents", docs)

nbText: """
"read" means the document was read and every field is as in the base document; otherwise the
fields that differ. Worth a look:

- **A list entry indented one space too far**: `- IT\n   - NO` is valid YAML. The second line
  continues the first entry, a plain string `IT - NO`, so yammy and NimYAML read one entry.
  openparser drops the second line and reads `IT`.
- **Front matter**: `fromYaml` and NimYAML's `load` refuse a file with a second document, as
  they should. In yammy, `splitFrontMatter` reads it ([Front matter](frontmatter.html)).
- **The Norway problem**: all three read `NO` and `1.10` into strings, because the field is a
  string. Typed parsing avoids it; what differs is what happens when the type doesn't fit.
"""

nbText: """
## The same mistakes

Two broken documents, and the whole message of each library:
"""

for e in cmp["errors"]:
  nbYaml("", e["doc"].getStr)
  var md = ""
  for lib in libs:
    md.add "**" & lib & "**\n\n```text\n" & e["results"][lib]["text"].getStr & "\n```\n\n"
  nbText md

nbText: """
NimYAML prints the line *after* the one at fault in the first case, and points nowhere in the
second; openparser's second message names neither the line nor the key.

## How this page is made

`bench/compare.nim` reads the documents with the three libraries, pinned (NimYAML and openparser
at the commits in `bench/run.sh` and `tests/corpus/fetch.sh`), and writes `bench/compare.json`,
which this page reads when the docs are built. `sh bench/run.sh` runs it again, together with the
[benchmarks](performance.html). Every Nim YAML library, alive or not, is surveyed in
[this explainer](https://pietroppeter.github.io/claude-artifacts/yamly/) (December 2026).
"""

finishPage
