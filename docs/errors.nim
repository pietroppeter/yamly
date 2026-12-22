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
    Db = object
      host: string
      port: int
    Server = object
      name: string
      db: Db
      replicas: seq[Db]

  let src = """
  name: candy
  db:
    host: db.local
    port: 5432
  replicas:
    - host: r1.local
      port: eighty
  """
  try:
    discard src.fromYaml(Server)
  except YamlError as e:
    echo e.msg

nbText: """
## Errors as data

The same error is a `YamlIssue` object: `msg` (the problem alone), `line`, `column`, `offset`
(in bytes), `path` and `snippet`. A `YamlError` carries it in its `issue` field, and three calls
give it to you without raising at all, which is what an editor, a form or a web page wants:
"""

nbCode:
  let issue = validate(src, Server)
  echo issue.line, ":", issue.column, " ", issue.path
  echo issue.msg

  var err = YamlIssue()
  let s = src.fromYaml(Server, err)   # the default value, and err, on error
  echo s.name == "", " ", err.msg.len > 0

  var text = ""
  discard "name: ok".fromYaml(Server, text)   # the issue as text, "" when valid
  echo text == ""

nbText: """
`fromFrontMatter` has the same overload with `err`. These calls never raise, on Nim, on the
JavaScript backend and on Nimony (where `fromYaml(s, T)` raises a bare `ValueError`, without the
issue: Nimony's errors are codes, not objects).

## Duplicate keys: always an error

YAML says a key appears once in a mapping, but many parsers keep the last value without a word.
yammy refuses the document, and says where the first one was. A key written in another style
that sets the same field is a duplicate too:
"""

nbCode:
  for doc in ["name: a\nname: b", "{name: a, name: b}", "db:\n  host: a\n  HOST: b", "db: {port: 1, po_rt: 2}"]:
    echo validate(doc, Server).msg

nbText: """
(`HOST` is not `host`: like Nim identifiers, keys match fields except for the first letter's case.
So `HOST` is an unknown key, skipped, and the third document is valid.)

## Strict mode

By default an unknown key is skipped, as in jsony: the file can carry more than this program
reads. With `strict = true` it is an error, and yammy suggests the field you probably meant:
"""

nbCode:
  let typo = "name: candy\ndb:\n  hots: db.local\n"
  echo typo.fromYaml(Server).db.host == ""          # lenient: the typo is skipped silently
  echo validate(typo, Server, strict = true)        # strict: caught

nbText: """
Use strict mode for files that belong to your program (its config), lenient mode for files that
other tools share (front matter that a static site generator also reads). Every call takes
`strict`: `fromYaml`, `fromFrontMatter`, `validate`.
"""

nbPlayground(@[
  Choice(value: "package", label: "Package (nimble-like)"),
  Choice(value: "server", label: "Server config"),
  Choice(value: "post", label: "Markdown post with front matter")], "typo", true,
  "Strict mode on: fix `vresion`, or switch strict off and watch it pass.")

nbText: """
## A gallery of messages

Each line below is a small document, checked against `Server` (above) at build time; the message
is yammy's own, as it is today.
"""

proc gallery(): Tabella =
  type Row = tuple[doc, msg: string]
  let docs = @[
    "name: [a, b]", "name: &x candy", "name: !!str candy", "db: {port: 08x}",
    "db:\n port: 1\n  host: a", "replicas:\n  - host: a\n   - host: b", "name: a\n---\nname: b",
    "name: \"open", "db:\n\thost: a", "replicas: yes", "name: Nim: the good parts", "? name\n: a"]
  var rows: seq[Row]
  for d in docs:
    let e = validate(d, Server)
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
