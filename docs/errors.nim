## Errors and strict mode: what an error says, how to get it as data, duplicate keys, strict
## mode, and a gallery of messages (computed, not copied).
import std/strutils
import nimib, tabelline, tabelline/nimib
import yammy
import site, blocks, toc

initPage("errors", "Errors and strict mode")

nbText: """
# <em>Errors</em> and strict mode
"""

nbLede: """
A config file is read by a program but written by a person. When it is wrong, yammy says where
(line, column, and the path of the value), why, and shows the line. Duplicate keys are always an
error, and strict mode makes unknown keys one too.
"""

nbTocHere

nbText: """
## What an error says

Every error points at the start of the token that caused it, with a 1-based line and column
(counted in characters, not bytes), the path of the value, and the line with a caret:
"""

nbCode:
  import yammy

  type
    Oven = object
      name: string
      temp: int
    Cake = object
      name: string
      slices: int
    Bakery = object
      name: string
      oven: Oven
      cakes: seq[Cake]

  let src = """
  name: Corner Bakery
  oven:
    name: big
    temp: 180
  cakes:
    - name: panettone
      slices: eight
  """
  try:
    discard src.fromYaml(Bakery)
  except YamlError as e:
    echo e.msg

nbText: """
## Errors as data

The same error is a `YamlIssue` object: `msg` (the problem alone), `line`, `column`, `offset`
(in bytes), `path` and `snippet`. A `YamlError` carries it in its `issue` field, and three calls
give it to you without raising at all, which is what an editor, a form or a web page wants:
"""

nbCode:
  let issue = validate(src, Bakery)
  echo issue.line, ":", issue.column, " ", issue.path
  echo issue.msg

  var err = YamlIssue()
  let p = src.fromYaml(Bakery, err)   # the default value, and err, on error
  echo p.name == "", " ", err.msg.len > 0

  var text = ""
  discard "name: Corner".fromYaml(Bakery, text)   # the issue as text, "" when valid
  echo text == ""

nbText: """
`fromFrontMatter` and `splitFrontMatter` have the same overload with `err`. These calls never raise, on Nim, on the
JavaScript backend and on Nimony (where `fromYaml(s, T)` raises a bare `ValueError`, without the
issue: Nimony's errors are codes, not objects).

## Duplicate keys: always an error

YAML says a key appears once in a mapping, but many parsers keep the last value without a word.
yammy refuses the document, and says where the first one was. A key written in another style
that sets the same field is a duplicate too:
"""

nbCode:
  for doc in ["name: Corner\nname: Sugar Shack", "{name: Corner, name: Sugar Shack}",
      "oven:\n  temp: 180\n  TEMP: 200", "cakes: [{name: biscotti, name: cannoli}]"]:
    echo validate(doc, Bakery).msg

nbText: """
(`TEMP` is not `temp`: like Nim identifiers, keys match fields except for the first letter's case.
So `TEMP` is an unknown key, skipped, and the third document is valid.)

## Strict mode

By default an unknown key is skipped, as in jsony: the file can carry more than this program
reads. With `strict = true` it is an error, and yammy suggests the field you probably meant:
"""

nbCode:
  let typo = "name: Corner\noven:\n  tmep: 180\n"
  echo typo.fromYaml(Bakery).oven.temp == 0      # lenient: the typo is skipped silently
  echo validate(typo, Bakery, strict = true)     # strict: caught

nbText: """
Use strict mode for files that belong to your program (its config), lenient mode for files that
other tools share (front matter that a static site generator also reads). Every call takes
`strict`: `fromYaml`, `fromFrontMatter`, `validate`.
"""

nbPlayground(@[
  Choice(value: "recipe", label: "Recipe"),
  Choice(value: "shop", label: "Bakery"),
  Choice(value: "post", label: "Markdown post with front matter")], "typo", true,
  "Strict mode on: fix `difficutly`, or switch strict off and watch it pass.")

nbText: """
## A gallery of messages

Each line below is a small document, checked against `Bakery` (above) at build time; the message
is yammy's own, as it is today.
"""

proc gallery(): Tabella =
  type Row = tuple[doc, msg: string]
  let docs = @[
    "name: [Corner, Sugar Shack]", "name: &x Corner", "name: !!str Corner", "oven: {temp: 18O}",
    "oven:\n temp: 180\n  name: big", "cakes:\n  - name: biscotti\n   - name: cannoli",
    "name: Corner\n---\nname: Sugar Shack", "name: \"Corner", "oven:\n\ttemp: 180", "cakes: yes",
    "name: Corner: since 1817", "? name\n: Corner"]
  var rows: seq[Row]
  for d in docs:
    let e = validate(d, Bakery)
    rows.add ("`" & d.replace("\n", "⏎").replace("\t", "⇥") & "`",
      (if e.msg.len == 0: "valid" else: $e.line & ":" & $e.column & " " & e.msg))
  tabella(rows):
    optCssTheme()
    optRowStriping()
    colsLabel {"doc": "Document (⏎ new line, ⇥ tab)", "msg": "line:column and message"}
    fmtMarkdown cols("doc")

nbTable gallery()

nbPlaygroundScript
finishPage
