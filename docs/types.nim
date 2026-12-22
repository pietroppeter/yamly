## Types and hooks: every type yammy reads and writes, and the jsony-style hooks.
import std/[options, tables, json, strutils]
import nimib, tabelline, tabelline/nimib
import yammy
import site, blocks, toc

initPage("types", "Types and hooks")

nbText: """
# <em>Types</em> and hooks
"""

nbLede: """
The Nim type is the schema: it decides what each value is. Here is every type yammy knows,
and the hooks, borrowed from [jsony](https://github.com/treeform/jsony), that change how a type
is read or written.
"""

nbTocHere

nbText: """
## Every type
"""

proc typesTable(): Tabella =
  type Row = tuple[nim, yaml, nimony: string]
  let rows: seq[Row] = @[
    ("`string`", "plain, `'single'`, `\"double\"`, `|` literal, `>` folded", "yes"),
    ("`char`", "a string of one character", "yes"),
    ("`bool`", "`true`, `false` (also `True`, `TRUE`…)", "yes"),
    ("integers", "`42`, `-7`, `0x2A`, `0o52`, `0b101010`, `1_000`", "yes"),
    ("floats", "`3.14`, `1e-3`, `.inf`, `-.inf`, `.nan`", "yes"),
    ("`enum`", "a value's name (style insensitive) or its ordinal", "yes"),
    ("`Option[T]`", "`null`, `~` or empty for `none`", "yes"),
    ("`ref T`", "`null`, `~` or empty for `nil`", "yes"),
    ("`object`", "a mapping, keys matching fields up to style", "yes"),
    ("object variant", "a mapping, the discriminator first", "not yet"),
    ("`seq[T]`, `array[N, T]`", "a sequence", "yes"),
    ("`set[T]`", "a sequence", "yes"),
    ("`HashSet`, `OrderedSet`", "a sequence", "not yet"),
    ("`Table`, `OrderedTable`", "a mapping, keys of the key type", "not yet"),
    ("tuple", "named: a mapping; unnamed: a sequence", "not yet"),
    ("`distinct`", "as its base type", "not yet"),
    ("`JsonNode`", "anything, scalars by the YAML 1.2 core schema", "not yet")]
  tabella(rows):
    optCssTheme()
    optRowStriping()
    colsLabel {"nim": "Nim type", "yaml": "YAML", "nimony": "Nimony"}
    fmtMarkdown cols("nim", "yaml")

nbTable typesTable()

nbText: """
All of them at once:
"""

nbCode:
  import yammy, std/[options, tables]

  type
    Color = enum red, green, blue
    ShapeKind = enum circle, rect
    Shape = object
      case kind: ShapeKind
      of circle: radius: float
      of rect: width, height: float
    Everything = object
      text: string
      initial: char
      on: bool
      count: int
      ratio: float
      color: Color
      maybe: Option[int]
      shape: Shape
      grid: array[3, int]
      colors: set[Color]
      scores: Table[string, int]
      point: tuple[x, y: int]

  let e = """
  text: |
    two
    lines
  initial: y
  on: true
  count: 0x10
  ratio: .5
  color: blue
  maybe: ~
  shape: {kind: circle, radius: 2}
  grid: [1, 2]
  colors: [red, blue]
  scores: {ann: 3, bob: 5}
  point: {x: 1, y: 2}
  """.fromYaml(Everything)
  echo e

nbText: """
## Writing YAML

`toYaml` writes block style, two spaces per level, and reads back to the same value. Any string
another YAML parser could misread is quoted (`"no"`, `"1.10"`, `"y"`; here even the key `y`),
and strings with line breaks become literal blocks:
"""

nbCode:
  echo e.toYaml

nbText: """
## Hooks

A hook is a proc you define next to your type; yammy calls it if it exists. On Nimony hooks are
not supported yet.

### Defaults: `newHook`

Called before parsing an object, to set defaults for keys the YAML leaves out:
"""

nbCode:
  type Server = object
    host: string
    port: int
    workers: int

  proc newHook(s: var Server) =
    s.host = "localhost"
    s.port = 8080
    s.workers = 4

  echo "port: 9000".fromYaml(Server)

nbText: """
### Other key names: `renameHook`

Called with each key before it is matched to a field. Keys already match up to style
(`user_name`, `user-name`, `userName`); this is for names that differ:
"""

nbCode:
  type Person = object
    name: string
    age: int

  proc renameHook(p: var Person, key: var string) =
    if key == "nome": key = "name"   # Italian files too
    if key == "eta": key = "age"

  echo "nome: Pietro\neta: 42".fromYaml(Person)

nbText: """
### After parsing: `postHook`

Called after an object is parsed: derive fields, or check what types can't say (raise a
`ValueError`; with `validate` it becomes an issue like any other):
"""

nbCode:
  type Range = object
    lo, hi: int

  proc postHook(r: var Range) =
    if r.lo > r.hi:
      raise newException(ValueError, "lo must not be above hi")

  echo "lo: 1\nhi: 5".fromYaml(Range)
  echo validate("lo: 9\nhi: 5", Range).msg

nbText: """
### Leaving fields out: `skipHook`

When writing, a field for which `skipHook(T, name)` is true is left out:
"""

nbCode:
  type Account = object
    user: string
    password: string

  proc skipHook(T: typedesc[Account], key: static string): bool =
    key == "password"

  echo Account(user: "pietro", password: "secret").toYaml

nbText: """
### A type of your own: `parseHook` and `dumpHook`

For full control, write both hooks for a type. A parse hook gets the context `y` (the
YAML text and position) and fills `v`; it can reuse the hooks of other types, like this one
that reads a version from a string:
"""

nbCode:
  type Version = object
    major, minor, patch: int

  proc parseHook(y: var YamlParseContext, v: var Version) =
    var s: string
    y.parseHook(s)                         # read it as a string first
    let parts = s.split('.')
    if parts.len != 3:
      y.errorTok("Expected a version like 1.2.3, found: " & s)   # points at the value
    v = Version(major: parseInt(parts[0]), minor: parseInt(parts[1]), patch: parseInt(parts[2]))

  proc dumpHook(y: var YamlDumpContext, v: Version) =
    y.dumpHook($v.major & "." & $v.minor & "." & $v.patch)

  type Release = object
    name: string
    version: Version

  let r = "name: yammy\nversion: 0.1.0".fromYaml(Release)
  echo r.version.minor
  echo r.toYaml
  echo validate("name: yammy\nversion: 0.1", Release)

nbText: """
`errorTok` raises at the start of the value just read, `error` at the current position, and
`errorAt(offset, msg)` anywhere: all three fill the same `YamlIssue`.
"""

finishPage
