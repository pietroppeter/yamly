## Edge cases that only Nim runs (tests/tboth.nim has those that Nimony runs too)
import std / [unittest, json, tables, options, hashes, strutils]
import yammy

type
  Holes = enum small = 1, large = 5
  Signed = enum below = -1, zero, above
  Label = distinct string
  Kind = enum pie, cake
  Sweet = object
    id: int
    case kind: Kind
    of pie: slices: int
    of cake: layers: string
  Baked = object
    minutes: int
  Tree = ref object
    next: Option[Tree]

proc `==`(a, b: Label): bool {.borrow.}
proc hash(a: Label): Hash {.borrow.}
proc postHook(b: var Baked) =
  if b.minutes < 0: raise newException(ValueError, "negative minutes")

suite "edges":
  test "enums with holes and negative values":
    check "large".fromYaml(Holes) == large
    check "5".fromYaml(Holes) == large
    expect YamlError: discard "3".fromYaml(Holes)
    check "-1".fromYaml(Signed) == below
    when not defined(js): # (there `$below` is not its name: a bug of Nim)
      check [below, above].toYaml.fromYaml(seq[Signed]) == @[below, above]

  test "ranges without 0":
    check "3".fromYaml(range[1..10]) == 3
    check "[1, 2]".fromYaml(seq[Positive]) == @[Positive(1), 2]
    check "-3".fromYaml(range[-5 .. -1]) == -3
    for bad in ["0", "11", "-1"]:
      expect YamlError: discard bad.fromYaml(range[1..10])

  test "distinct string keys are read once":
    for k in ["a #b", "'a'", "x: y", " a", "null"]:
      let t = {Label(k): 1}.toTable
      check t.toYaml.fromYaml(Table[Label, int]) == t

  test "JsonNode numbers follow the core schema":
    check $low(int64) == $($low(int64)).fromYaml(JsonNode)
    check "0x10".fromYaml(JsonNode) == %16
    for s in ["0b11", "-0x10", "0X10", "0O7"]:
      check s.fromYaml(JsonNode) == %s

  test "strict mode knows the fields of the other branches":
    check "put 'kind' first" in "layers: a\nkind: cake".validate(Sweet, strict = true).msg
    check "Key 'id' sets" notin "id: 1\nkind: cake\nlayers: a".validate(Sweet, strict = true).msg
    check "kind: cake\nKind: pie".validate(Sweet).msg == "" # another key: skipped
    check "sets field 'kind' again" in "kind: cake\nki-nd: pie".validate(Sweet).msg

  test "an error of a hook is at its object":
    let e = "a:\n  minutes: -1\nb: {}".validate(Table[string, Baked])
    check e.msg == "negative minutes"
    check (e.line, e.column, e.path) == (2, 3, "a")

  test "the depth limit comes before Nim's own":
    var s = ""
    for i in 0 ..< maxDepth + 10: s.add repeat(' ', i) & "next:\n"
    check "nested deeper" in s.validate(Tree).msg

  test "front matter: a tab after the dashes":
    let (t, body) = "---\t\na: 1\n---\t\nbody".splitFrontMatter(Table[string, int])
    check t["a"] == 1 and body == "body"
