## In the browser: yammy compiled with `nim js`, validate for web pages and editors, a live
## checker, and a form generated from a type.
import std/[os, strutils]
import nimib
import site, blocks, toc

initPage("js", "yammy in the browser")

let docsDir = currentSourcePath().parentDir

nbText: """
# yammy in the <em>browser</em>
"""

nbLede: """
yammy is plain Nim with no C dependencies, so `nim js` compiles it to JavaScript as it is, and CI
runs every test on node. Errors come as data, so a web page can show them where they belong.
Everything live on this site is the real parser.
"""

nbTocHere

nbText: """
## validate

`validate(yaml, T, strict)` returns a `YamlIssue` and never raises: `msg` is `""` when the YAML
fits the type. It is what an editor or a form needs: a line and column to underline, a path to
show next to the right field.

To call it from JavaScript, export one proc per type you want to check:

```nim
import yammy, std/json

type Config = object
  name: string
  port: int

proc checkConfig(yaml: cstring, strict: bool): cstring {.exportc.} =
  ## "" when valid, else the issue as JSON
  let e = validate($yaml, Config, strict)
  if e.msg.len == 0: "" else: cstring($ %*{"line": e.line, "column": e.column,
    "path": e.path, "message": e.msg})
```

```text
nim js -d:release -o:checker.js checker.nim
```

and in the page, `checkConfig(textarea.value, true)` on every input event.

## A live checker

The checker on these pages is [playground.nim](""" & repo & """/blob/master/docs/playground.nim),
about 70 lines for the checker: one `case` over the types it offers, `toYaml` to show what was
read, `$issue` to show what went wrong. The types it knows:
"""

let src = readFile(docsDir / "playground.nim")
let typesAt = src.find("type\n  Dependency")
let typesEnd = src.find("\nproc check")
nbText: "```nim\n" & src[typesAt ..< typesEnd].strip & "\n```"

nbPlayground(@[
  Choice(value: "json", label: "JsonNode (any YAML in the dialect)"),
  Choice(value: "package", label: "Package (nimble-like)"),
  Choice(value: "server", label: "Server config"),
  Choice(value: "post", label: "Markdown post with front matter")], "", false,
  "With `JsonNode` there is no type to go by, so plain values follow the YAML 1.2 core schema.")

nbText: """
## A form from a type

The type is the schema, so it can also be the form. Below, the form is generated at compile time
from the type `AppConfig` (with `fieldPairs`): an `enum` becomes a select, a `bool` a checkbox, an
`int` a number field, an `Option` a field that may stay empty, a nested object a group, a
`seq[string]` one line per entry. Edit either side: the form writes YAML with `toYaml`, and YAML
typed on the right is parsed (strictly) and fills the form, or says what is wrong (try
`mode: prod`).
"""

let feAt = src.find("type\n  Mode")
let feEnd = src.find("\nfunc fid")
nbText: "```nim\n" & src[feAt ..< feEnd].strip & "\n```"

nbFormEditor("The type above, as a form and as YAML, kept in sync both ways. Three small generic " &
  "procs walk the type: `render` (HTML), `fill` (object → form), `read` (form → object), in " &
  "[playground.nim](" & repo & "/blob/master/docs/playground.nim).")

nbText: """
## Size

The script of this page (the checker, the form editor and every type above) is """ &
  $(playgroundJs().len div 1024) & """ KB of JavaScript, inlined, before compression. Most of it is
`JsonNode` and the tables; a page that checks one type is smaller.
"""

nbPlaygroundScript
finishPage
