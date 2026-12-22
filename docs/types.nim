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
    ("object variant", "a mapping, the discriminator first", "yes"),
    ("`seq[T]`, `array[N, T]`", "a sequence", "yes"),
    ("`set[T]`", "a sequence", "yes"),
    ("`HashSet`, `OrderedSet`", "a sequence", "`HashSet` only"),
    ("`Table`, `OrderedTable`", "a mapping, keys of the key type", "yes"),
    ("tuple", "named: a mapping; unnamed: a sequence", "yes"),
    ("`distinct`", "as its base type", "yes"),
    ("`JsonNode`", "anything, scalars by the YAML 1.2 core schema", "its own `JsonTree`")]
  tabella(rows):
    optCssTheme()
    optRowStriping()
    colsLabel {"nim": "Nim type", "yaml": "YAML", "nimony": "Nimony"}
    fmtMarkdown cols("nim", "yaml", "nimony")

nbTable typesTable()

nbText: """
All of them at once:
"""

nbCode:
  import yammy, std/[options, tables]

  type
    Flavour = enum pistacchio, nocciola, stracciatella, limone
    PortionKind = enum slice, scoop
    Portion = object
      case kind: PortionKind
      of slice: grams: float
      of scoop: scoops: int
    Gelato = object
      name: string
      initial: char
      artisanal: bool
      count: int
      sugar: float
      flavour: Flavour
      topping: Option[string]
      portion: Portion
      podium: array[3, Flavour]
      flavours: set[Flavour]
      sold: Table[string, int]
      cone: tuple[size, price: int]
      story: string

  let g = """
  name: Gelateria del Ponte
  initial: G
  artisanal: true
  count: 0x10
  sugar: .18
  flavour: pistacchio
  topping: ~
  portion: {kind: scoop, scoops: 2}
  podium: [pistacchio, nocciola]
  flavours: [limone, stracciatella]
  sold: {pistacchio: 42, limone: 17}
  cone: {size: 2, price: 3}
  story: |
    Since 1952,
    by the bridge.
  """.fromYaml(Gelato)
  echo g

nbText: """
## Writing YAML

`toYaml` writes block style, two spaces per level, and reads back to the same value. Any string
another YAML parser could misread is quoted (`"no"`, `"1.10"`, `"y"`, `"NO"`), and strings with
line breaks become literal blocks:
"""

nbCode:
  echo g.toYaml

nbText: """
### When a string is quoted

yammy itself would read every string back right without quotes: the field's type decides what a
value is. The quotes are for the other programs that read the same file (PyYAML, GitHub Actions,
Kubernetes, an editor's highlighter), which guess the type from the text, the guess behind the
Norway problem. So `toYaml` asks one question of each string, whatever the type around it: could
a YAML parser, 1.1 or 1.2, read this plain text as something else, or not read it at all?
Then it is double quoted. That is the case when:

- it would not be valid plain YAML: it is empty, starts with an indicator
  (`- ? : , [ ] { } # & * ! | > ' " % @` and the backtick), starts or ends with a space, ends with
  `:`, or has `: `, ` #` or a control character inside;
- some parser would read another type: the booleans and nulls of 1.1 and 1.2 in any case
  (`yes no on off y n true false null ~`), `.inf`, `.nan`, `<<`, `=`, and anything that starts
  like a number (`1.10`, `1:20`, which 1.1 reads as 80, `010`, `0x3`).

Strings with line breaks are written as literal blocks instead. Values that are not strings
(numbers, bools, enums) are always plain.

Why not quote every string? It would be simpler and could never miss, but the output would stop
looking like YAML a person wrote: `name: "Pasticceria Cova"` on every line, noisy diffs against
files written by hand. yammy wants files people read and edit. The check errs on the safe side
instead: anything that starts with a digit is quoted, even `3 cannoli`, so the worst it does is
an extra pair of quotes, never a value read wrong.
"""

nbCode:
  echo @["NO", "IT", "yes", "1.10", "1:20", "3 cannoli", "~", "- dash", "Pasticceria Cova",
         "tiramisù", "a: b", "sì"].toYaml

nbText: """
## Hooks

A hook is a proc you define next to your type; yammy calls it if it exists, on Nim and on
Nimony.

### Defaults: `newHook`

Called before parsing an object, to set defaults for keys the YAML leaves out:
"""

nbCode:
  type Oven = object
    name: string
    temp: int
    minutes: int

  proc newHook(o: var Oven) =
    o.name = "forno"
    o.temp = 180
    o.minutes = 45

  echo "temp: 160".fromYaml(Oven)

nbText: """
### Other key names: `renameHook`

Called with each key before it is matched to a field. Keys already match up to style
(`user_name`, `user-name`, `userName`); this is for names that differ:
"""

nbCode:
  type Dessert = object
    name: string
    servings: int

  proc renameHook(d: var Dessert, key: var string) =
    if key == "nome": key = "name"           # Italian files too
    if key == "porzioni": key = "servings"

  echo "nome: Zuppa inglese\nporzioni: 8".fromYaml(Dessert)

nbText: """
### After parsing: `postHook`

Called after an object is parsed: derive fields, or check what types can't say (raise a
`ValueError`; with `validate` it becomes an issue like any other):
"""

nbCode:
  type Bake = object
    minMinutes, maxMinutes: int

  proc postHook(b: var Bake) =
    if b.minMinutes > b.maxMinutes:
      raise newException(ValueError, "minMinutes must not be above maxMinutes")

  echo "min_minutes: 40\nmax_minutes: 50".fromYaml(Bake)
  echo validate("min_minutes: 50\nmax_minutes: 40", Bake).msg

nbText: """
### Leaving fields out: `skipHook`

When writing, a field for which `skipHook(T, name)` is true is left out:
"""

nbCode:
  type Recipe = object
    name: string
    secret: string

  proc skipHook(T: typedesc[Recipe], key: static string): bool =
    key == "secret"

  echo Recipe(name: "Tiramisù", secret: "a drop of Marsala").toYaml

nbText: """
### A type of your own: `parseHook` and `dumpHook`

For full control, write both hooks for a type. A parse hook gets the context `y` (the
YAML text and position) and fills `v`; it can reuse the hooks of other types, like this one
that reads a weight like `500g` or `1kg` from a string:
"""

nbCode:
  type Grams = distinct int

  proc parseHook(y: var YamlParseContext, v: var Grams) =
    var s: string
    y.parseHook(s)                         # read it as a string first
    if s.endsWith("kg") and s[0 ..< ^2].allCharsInSet(Digits):
      v = Grams(parseInt(s[0 ..< ^2]) * 1000)
    elif s.endsWith("g") and s[0 ..< ^1].allCharsInSet(Digits) and s.len > 1:
      v = Grams(parseInt(s[0 ..< ^1]))
    else:
      y.errorTok("Expected a weight like 500g or 1kg, found: " & s)   # points at the value

  proc dumpHook(y: var YamlDumpContext, v: Grams) =
    y.dumpHook($int(v) & "g")

  type Panettone = object
    flour: Grams
    butter: Grams
    raisins: Grams

  let p = "flour: 1kg\nbutter: 300g\nraisins: 250g".fromYaml(Panettone)
  echo int(p.flour)
  echo p.toYaml
  echo validate("flour: 1kg\nbutter: un etto", Panettone)

nbText: """
`errorTok` raises at the start of the value just read, `error` at the current position, and
`errorAt(offset, msg)` anywhere: all three fill the same `YamlIssue`.
"""

finishPage
