## The home page of the docs: what yammy is, a tour in runnable code, a live checker.
import std/[options, strutils]
import nimib, tabelline, tabelline/nimib
import yammy
import site, blocks, toc

initPage("index", "yammy: sweet typed yaml dialect without hell")

nbText: """
# yammy, <em>sweet</em> typed yaml
"""

nbLede: """
A sweet typed yaml dialect without hell. **yammy** reads YAML straight into your Nim types, the way [jsony](https://github.com/treeform/jsony)
reads JSON. Your types are the schema, and the YAML from hell is an error, not a surprise.
No dependencies, Nim ≥ 1.6 for C, Nim 2 for JavaScript, and it also compiles with Nimony.
"""

nbTocHere

nbText: """
## Install

```text
nimble install https://github.com/pietroppeter/yammy
```

## A tour

Describe what you expect with a Nim type, and parse:
"""

nbCode:
  import yammy, std/options

  type
    Dependency = object
      name: string
      version: Option[string]
    Package = object
      name: string
      version: string
      tags: seq[string]
      dependencies: seq[Dependency]

  let p = """
  name: yammy
  version: 1.10        # a string field: "1.10", not 1.1
  tags: [yaml, nim]
  dependencies:
    - name: nim
      version: ">= 1.6.0"
    - name: jsony
  """.fromYaml(Package)

  echo p.version
  echo p.dependencies[1].version.isNone

nbText: """
And back, with `toYaml`. Strings that another YAML parser could read as something else are quoted,
so the file means the same thing everywhere:
"""

nbCode:
  echo p.toYaml

nbText: """
When the YAML doesn't fit the type, the error says where, and why:
"""

nbCode:
  try:
    discard "name: yammy\nversion: 1\ntags: yes\n".fromYaml(Package)
  except YamlError as e:
    echo e.msg

nbText: """
## Try it

yammy is plain Nim, so `nim js` compiles it to JavaScript as it is. This box is the real parser,
running in your browser as you type. Pick the type the YAML must fit; *Server config* starts
broken on purpose.
"""

nbPlayground(@[
  Choice(value: "server", label: "Server config"),
  Choice(value: "package", label: "Package (nimble-like)"),
  Choice(value: "post", label: "Markdown post with front matter"),
  Choice(value: "json", label: "JsonNode (any YAML in the dialect)")], "", false,
  "Valid YAML is shown back as `toYaml` writes it; an issue shows its line and a caret. " &
  "The types are on the [In the browser](js.html) page.")

nbText: """
## What's inside
"""

nbCards(@[
  ("dialect.html", "The dialect", "What yammy reads: block and flow style, every string style, " &
    "and what is left out on purpose (anchors, tags, `yes`)."),
  ("errors.html", "Errors & strict mode", "Line, column, path and a caret. Duplicate keys are " &
    "always an error; in strict mode, unknown keys too."),
  ("frontmatter.html", "Front matter", "The YAML at the top of a Markdown file, into a type, " &
    "with the body apart."),
  ("types.html", "Types & hooks", "Every type yammy reads and writes, and the jsony-style hooks " &
    "to change how."),
  ("js.html", "In the browser", "`validate` for web pages and editors, and a form generated " &
    "from a type."),
  ("api.html", "API", "Every exported name, from the source."),
])

nbText: """
## Compared

yammy is for config files and front matter that people write by hand. If you need all of YAML
(anchors, tags, several documents), use NimYAML.
"""

proc compared(): Tabella =
  type Row = tuple[what, yammy, nimyaml, openparser: string]
  let rows: seq[Row] = @[
    ("YAML", "a dialect", "all of 1.2", "1.2"),
    ("anchors, tags", "an error", "yes", "yes"),
    ("`yes` into a bool", "an error", "an error", "`true`"),
    ("duplicate keys", "an error", "an error", "the last wins"),
    ("unknown keys", "skipped, or an error (strict)", "an error", "skipped"),
    ("front matter", "yes", "no", "yes"),
    ("dependencies", "none", "none", "several"),
    ("Nim", "≥ 1.6 (JS: ≥ 2), Nimony", "≥ 2.0", "≥ 2.2.10")]
  tabella(rows):
    optCssTheme()
    optRowStriping()
    colsLabel {"what": "", "yammy": "yammy", "nimyaml": "NimYAML", "openparser": "openparser/yaml"}
    fmtMarkdown cols("what", "yammy", "nimyaml", "openparser")

nbTable compared()

nbText: """
NimYAML is [flyx/NimYAML](https://github.com/flyx/NimYAML), openparser is
[openpeeps/openparser](https://github.com/openpeeps/openparser). Every YAML library of the Nim
ecosystem, with the same nine documents read by three of them, is in
[this explainer](https://pietroppeter.github.io/claude-artifacts/yamly/) (December 2026).

## Nimony

yammy compiles with [Nimony](https://github.com/nim-lang/nimony), the compiler that becomes Nim 3,
from the same code: `parse.nim` and `dump.nim` import one small compatibility module,
`yammy/nimony.nim`, when `defined(nimony)`. CI runs the shared tests on a pinned Nimony.
Scalars, strings, objects, `seq`, `array`, `set`, `Option`, `ref`, strict mode, front matter and
errors as data work there; `JsonNode`, tables, tuples, variants, `distinct` and hooks are Nim only,
for now. Nimony raises error codes, not exception objects: use `validate`, or the overloads that
take `err`, to get the issue.
"""

nbPlaygroundScript
finishPage
