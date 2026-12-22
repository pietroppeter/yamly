## Reads the same nine documents into the same Nim type with yammy, NimYAML and openparser/yaml,
## and the same two broken documents for their error messages. Prints JSON (bench/compare.json,
## committed; the Compared page reads it). Run by bench/run.sh, next to the benchmarks.
import std/[json, strutils]
import yammy
import yaml
import openparser/yaml as op

type Shop* = object
  name*: string
  code*: string
  seats*: int
  open*: bool
  shipsTo*: seq[string]

const base = "name: Corner Bakery\ncode: x\nseats: 8\nopen: false\nshipsTo: []\n"

proc with(key, line: string): string =
  ## base, with the line of `key` replaced (or dropped when line is "")
  for l in base.splitLines:
    if l.len == 0: continue
    if l.startsWith(key & ":"):
      if line.len > 0: result.add line & "\n"
    else: result.add l & "\n"

let cases = @[
  ("norway", "The Norway problem: `NO` and `1.10` into strings",
    "name: NO\ncode: 1.10\nseats: 8\nopen: false\nshipsTo: [IT, NO]\n"),
  ("yes", "`yes` into a bool", with("open", "open: yes")),
  ("unknown", "A misspelled key (`nmae`)", base & "nmae: Sugar Shack\n"),
  ("missing", "A key left out (`code`)", with("code", "")),
  ("duplicate", "The same key twice", base & "name: Sugar Shack\n"),
  ("anchor", "An anchor and an alias", with("name", "name: &x Corner").replace("code: x", "code: *x")),
  ("indent", "A list entry indented one space too far", with("shipsTo", "shipsTo:\n  - IT\n   - NO")),
  ("badint", "`eight` into an int", with("seats", "seats: eight")),
  ("frontmatter", "A Markdown file with front matter", "---\n" & base & "---\n# Corner Bakery\n")]

let broken = @[with("seats", "seats: eight"), "name: Corner Bakery\n  seats: [8, 12\n"]

proc show(s: Shop): string =
  ## compact: only what differs from the base document
  var parts: seq[string]
  if s.name != "Corner Bakery": parts.add "name " & s.name.escape
  if s.code != "x": parts.add "code " & s.code.escape
  if s.seats != 8: parts.add "seats " & $s.seats
  if s.open: parts.add "open true"
  if s.shipsTo.len > 0: parts.add "shipsTo " & $s.shipsTo
  if parts.len > 0: parts.join(", ") else: "read"

proc readYammy(doc: string): (bool, string) =
  try: (true, doc.fromYaml(Shop).show)
  except YamlError as e: (false, e.msg)

proc readNimYaml(doc: string): (bool, string) =
  try:
    var s: Shop
    load(doc, s)
    (true, s.show)
  except YamlLoadingError as e: (false, e.msg & "\n" & e.lineContent)
  except CatchableError as e: (false, e.msg)

proc readOpenparser(doc: string): (bool, string) =
  try: (true, op.parseYAML(doc, Shop).show)
  except CatchableError as e: (false, e.msg)

proc all(doc: string): JsonNode =
  result = newJObject()
  for (lib, f) in [("yammy", readYammy), ("NimYAML", readNimYaml), ("openparser", readOpenparser)]:
    let (ok, text) = f(doc)
    result[lib] = %*{"ok": ok, "text": text.strip}

var res = %*{"cases": [], "errors": []}
for (id, what, doc) in cases:
  res["cases"].add %*{"id": id, "what": what, "doc": doc, "results": all(doc)}
for doc in broken:
  res["errors"].add %*{"doc": doc, "results": all(doc)}
echo res.pretty
