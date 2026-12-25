## The part of the test suite that runs on both compilers, Nim and Nimony, with plain
## asserts (Nimony has no unittest yet). Nim: `nim r tests/tboth.nim`;
## Nimony: `nimony c -r -p:src tests/tboth.nim`. Prints one line per group and "ok".
import std/[options, strutils, tables, sets, json]
when defined(nimony):
  import std/[assertions, syncio]
  {.feature: "lenientnils".}   # `next: ref Db` may be nil, as in Nim
  {.feature: "assumeSync".}    # the `failures` counter is a plain global
import yammy

var failures = 0
proc check(label: string, ok: bool) =
  if not ok:
    inc failures
    echo "FAIL ", label

proc parses[T](x: typedesc[T], src: string): T =
  var err = ""
  result = src.fromYaml(T, err)
  check(src & " -> " & err, err.len == 0)

proc fails[T](x: typedesc[T], src, part: string) =
  ## the error message (as text) contains `part`
  var err = ""
  discard src.fromYaml(T, err)
  check("expected error with '" & part & "' for: " & src & ", got: '" & err & "'", part in err)

type
  Color = enum red, green, blue
  Db = object
    host: string
    port: int
    ssl: bool
  Server = object
    name: string
    port: int
    ratio: float
    debug: bool
    color: Color
    tags: seq[string]
    contact: Option[string]
    db: Db
    grid: array[3, int]
    flags: set[Color]
    next: ref Db
  Nest = object
    n: seq[Nest]
  Doc = object
    text: string
    folded: string
    quoted: string
    single: string

# scalars
block:
  check("int", parses(int, "42") == 42)
  check("hex", parses(int, "0x1F") == 31)
  check("octal", parses(int, "0o17") == 15)
  check("binary", parses(int8, "-0b101") == -5)
  check("uint8", parses(uint8, "255") == 255)
  check("float", parses(float, "1.5e2") == 150.0)
  check("inf", parses(float, ".inf") == Inf)
  check("bool", parses(bool, "True"))
  check("enum", parses(Color, "blue") == blue)
  check("enum ordinal", parses(Color, "1") == green)
  check("char", parses(char, "x") == 'x')
  check("none", parses(Option[int], "~").isNone)
  check("some", parses(Option[int], "3").get == 3)
  echo "scalars"

# strings: the dialect from hell stays strings
block:
  check("norway", parses(string, "NO") == "NO")
  check("version", parses(string, "1.10") == "1.10")
  check("sexagesimal", parses(string, "22:22") == "22:22")
  let d = parses(Doc, "text: |\n  line 1\n  line 2\nfolded: >-\n  a\n  b\nquoted: \"tab\\tend \\u00e8\"\nsingle: 'it''s'\n")
  check("literal", d.text == "line 1\nline 2\n")
  check("folded", d.folded == "a b")
  check("double quoted", d.quoted == "tab\tend è")
  check("single quoted", d.single == "it's")
  check("plain multi line", parses(string, "a\n b\n\n c") == "a b\nc")
  echo "strings"

# containers
block:
  let s = parses(Server, """
# a server
name: candy
port: 8080
ratio: .5
debug: true
color: green
tags: [a, "b c"]
contact:
extra: {x: [1, {y: 2}], z: [w]}   # unknown keys are skipped
db:
  host: db.local
  port: 5432
  ssl: true
grid:
  - 1
  - 2
flags: [red, blue]
next: {host: n, port: 1}
""")
  check("name", s.name == "candy")
  check("ratio", s.ratio == 0.5)
  check("color", s.color == green)
  check("flow seq", s.tags == @["a", "b c"])
  check("empty option", s.contact.isNone)
  check("nested", s.db.host == "db.local" and s.db.port == 5432 and s.db.ssl)
  check("array", s.grid[0] == 1 and s.grid[1] == 2 and s.grid[2] == 0)
  check("set", s.flags == {red, blue})
  check("ref", s.next != nil and s.next.host == "n")
  check("seq at key indent", parses(seq[string], "- a\n- b").len == 2)
  check("seq of objects", parses(seq[Db], "- host: a\n  port: 1\n- host: b\n").len == 2)
  echo "containers"

# errors
block:
  fails(int, "eighty", "Invalid integer: eighty")
  fails(bool, "yes", "Invalid bool")
  fails(Color, "purple", "Invalid value for enum")
  fails(Server, "name: &a x", "anchors, aliases, tags and directives are not supported")
  fails(Server, "port: 1\n\tdebug: true", "Tabs are not allowed")
  fails(Server, "tags: [a, b", "Unterminated flow sequence")
  fails(Server, "name: a\n---\nname: b", "A second document: use fromYamlDocs")
  fails(uint8, "256", "Integer out of range")
  fails(Db, "host: a\nhost: b", "Duplicate key 'host' (first at line 1)")
  fails(Db, "{port: 1, port: 2}", "Duplicate key 'port'")
  fails(Nest, "{n: [".repeat(120), "nested deeper than 200 levels")
  echo "errors"

# errors as data: line, column (1-based, at the token), path, snippet
block:
  let e = validate("name: a\ndb:\n  host: h\n  port: eighty\n", Server)
  check("issue msg", e.msg == "Invalid integer: eighty")
  check("issue line", e.line == 4)
  check("issue column", e.column == 9)
  check("issue path", e.path == "db.port")
  check("issue snippet", e.snippet == " 4 |   port: eighty\n   |         ^")
  check("issue text", $e == "line 4, column 9, at db.port: Invalid integer: eighty\n" & e.snippet)
  check("issue seq path", validate("tags: [a, b]\ngrid: [1, x]", Server).path == "grid[1]")
  check("utf-8 column", validate("name: café\nport: 1 x", Server).column == 7)
  check("valid", validate("name: a", Server).msg == "")
  echo "issues"

# strict mode: unknown keys are an error
block:
  var err = ""
  discard "name: a\nnmae: b".fromYaml(Server, err, strict = true)
  check("strict did you mean", "Unknown key 'nmae'. Did you mean 'name'?" in err)
  discard "host: a\nzzz: b".fromYaml(Db, err, strict = true)
  check("strict expected", "Expected one of: host, port, ssl." in err)
  discard "host: a\nzzz: b".fromYaml(Db, err)
  check("lenient by default", err == "")
  fails(Db, "port: 1\npo_rt: 2", "Key 'po_rt' sets field 'port' again")
  check("style", fieldMatches("userName", "user-name") and fieldMatches("userName", "user_name") and
    fieldMatches("userName", "USERNAME") == false and fieldMatches("a", "a_") and not fieldMatches("ab", "a"))
  echo "strict"

# front matter
block:
  type Page = object
    title: string
    tags: seq[string]
  let md = "---\ntitle: Candy\ntags: [a, b]\n---\n# Candy\n\ntext\n"
  var
    body = ""
    e = YamlIssue()
  let (p, b) = md.splitFrontMatter(Page, e)
  check("front matter", e.msg == "" and p.title == "Candy" and p.tags == @["a", "b"])
  check("body", b == "# Candy\n\ntext\n")
  let doc = "# just text".splitFrontMatter(Page, e)
  check("no front matter", doc.meta.title == "" and e.msg == "" and doc.body == "# just text")
  let com = "--- # about\r\ntitle: Candy\n--- # end\ntext".splitFrontMatter(Page, e)
  check("comments on the --- lines", e.msg == "" and com.meta.title == "Candy" and com.body == "text")
  check("not a comment", "---# x\ntitle: a\n---\n".splitFrontMatter(Page, e).meta.title == "" and
    "--- x\ntitle: a\n---\n".splitFrontMatter(Page, e).meta.title == "")
  check("meta only", md.fromFrontMatter(Page, e).title == "Candy")
  var yaml = ""
  check("split", splitFrontMatter(md, yaml, body) and yaml == "title: Candy\ntags: [a, b]\n")
  check("split none", not splitFrontMatter("# x", yaml, body) and body == "# x")
  discard "---\ntitle: x\ntags: [a\n---\n".fromFrontMatter(Page, e)
  check("front matter error line", e.line == 4 and e.msg.len > 0)
  discard "---\ntitle: x\n".fromFrontMatter(Page, e)
  check("not closed", "not closed" in e.msg and e.line == 1)
  discard "---\ntitle: x\nlang: it\n...\nbody".fromFrontMatter(Page, e, strict = true)
  check("front matter strict", e.line == 3 and "Unknown key 'lang'" in e.msg)
  echo "front matter"

# multiple documents
block:
  var e = YamlIssue()
  let docs = fromYamlDocs("# menu\nhost: a\n---\nhost: b\n...\n---\n---\nhost: c\n...\nhost: d\n", Db, e)
  check("docs", e.msg == "" and docs.len == 4 and docs[1].host == "b" and docs[3].host == "d")
  var n = 0
  try:
    for d in yamlDocs("host: a\n---\nhost: b\n", Db):
      n += d.host.len
  except:
    discard
  check("yamlDocs", n == 2)
  check("docs scalars", fromYamlDocs("--- 1\n--- 2\n", int, e).len == 2)
  check("docs empty", fromYamlDocs("", int, e).len == 0 and e.msg == "")
  discard fromYamlDocs("host: a\n---\nport: x\n", Db, e)
  check("docs error line", e.line == 3 and e.path == "port")
  discard fromYamlDocs("host: a\n---\nhots: b\n", Db, e, strict = true)
  check("docs strict", "Did you mean 'host'" in e.msg)
  echo "documents"

# tables, sets, tuples, distinct and hooks: the rest of the types
type
  Grams = distinct int
  Oven = object
    temp: int
    minutes: int
  Dessert = object
    name: string
    portions: int
  Bake = object
    minutes: int
    hours: float

  Shape = enum round, square
  Cake = object
    name: string
    case shape: Shape
    of round: diameter: int
    of square: side: int

proc `==`(a, b: Grams): bool {.borrow.}
proc newHook(o: var Oven) = o.temp = 180
proc renameHook(d: var Dessert, key: var string) =
  if key == "nome": key = "name"
  elif key == "porzioni": key = "portions"
proc skipHook(T: typedesc[Dessert], key: static string): bool = key == "portions"
proc postHook(b: var Bake) = b.hours = float(b.minutes) / 60.0

block:
  let t = parses(Table[string, int], "tiramisu: 6\ncannoli: 12")
  check("table", t.len == 2 and t.getOrDefault("cannoli") == 12)
  let ot = parses(OrderedTable[string, int], "b: 1\na: 2\nc: 3")
  var keys = ""
  for k, v in ot.pairs: keys.add k
  check("ordered table", keys == "bac")
  check("int keys", parses(Table[int, string], "1: uno\n2: due").getOrDefault(2) == "due")
  fails(Table[string, int], "a: 1\na: 2", "Duplicate key 'a'")
  fails(Table[int, string], "x: uno", "Invalid key 'x'")
  let hs = parses(HashSet[string], "[panna, cacao, panna]")
  check("hash set", hs.len == 2 and "cacao" in hs)
  let os = parses(OrderedSet[string], "[panna, cacao, panna, caffè]")
  var order = ""
  for e in os.items: order.add e & " "
  check("ordered set: " & order, order == "panna cacao caffè ")
  let tu = parses((string, int), "[babà, 3]")
  check("tuple", tu[0] == "babà" and tu[1] == 3)
  fails((string, int), "[a, 1, 2]", "Too many entries for tuple")
  let nt = parses(tuple[name: string, slices: int], "name: torta\nslices: 8")
  check("named tuple", nt.name == "torta" and nt.slices == 8)
  check("distinct", parses(Grams, "500") == Grams(500))
  check("newHook", parses(Oven, "minutes: 40").temp == 180)
  let d = parses(Dessert, "nome: panettone\nporzioni: 10")
  check("renameHook", d.name == "panettone" and d.portions == 10)
  check("postHook", parses(Bake, "minutes: 90").hours == 1.5)
  let c = parses(Cake, "name: torta caprese\nshape: square\nside: 24")
  check("variant", c.name == "torta caprese" and c.shape == square and c.side == 24)
  check("variant default", parses(Cake, "diameter: 26").diameter == 26)
  var err = ""
  discard "shape: square\ndiameter: 26".fromYaml(Cake, err, strict = true)
  check("variant other branch: " & err, "Unknown key 'diameter'. Expected one of: name, shape, side." in err)
  # untyped values: std/json's JsonNode on Nim, JsonTree on Nimony
  const src = "name: tiramisù\nlayers: 3\nsweet: yes\nfresh: true\nversion: 1.10.2\ntags: [caffè, \"cacao\"]\nnote: ~\n"
  const want = """{"name":"tiramisù","layers":3,"sweet":"yes","fresh":true,"version":"1.10.2","tags":["caffè","cacao"],"note":null}"""
  when defined(nimony):
    var j = parses(JsonTree, src)
    check("json: " & $j, $j == want)
    let back = j.root.toYaml
  else:
    check("json: " & $parses(JsonNode, src), $parses(JsonNode, src) == want)
    let back = parses(JsonNode, src).toYaml
  const src2 = "pan di spagna:\n  - eggs: 4\n    sugar: 120.5\n  - {}\n  - []\n  -\n"
  const want2 = """{"pan di spagna":[{"eggs":4,"sugar":120.5},{},[],null]}"""
  when defined(nimony):
    var j2 = parses(JsonTree, src2)
    check("json nested: " & $j2, $j2 == want2)
  else:
    check("json nested: " & $parses(JsonNode, src2), $parses(JsonNode, src2) == want2)
  check("dump json: " & back, back == "name: tiramisù\nlayers: 3\nsweet: \"yes\"\nfresh: true\nversion: \"1.10.2\"\ntags:\n  - caffè\n  - cacao\nnote: null")
  check("dump variant", c.toYaml == "name: torta caprese\nshape: square\nside: 24")
  echo "types"

# dump, and back
block:
  var s = Server(name: "no", port: 80, ratio: 2.5, color: blue, tags: @["x", "1.10"],
    contact: some("me"), db: Db(host: "h", port: 1), grid: [1, 2, 3], flags: {green})
  let y = s.toYaml
  check("dump quotes", "name: \"no\"" in y and "- \"1.10\"" in y)
  let back = parses(Server, y)
  check("round trip", back.name == s.name and back.tags == s.tags and back.contact == s.contact and
    back.db.host == "h" and back.grid[2] == 3 and back.flags == {green} and back.next == nil)
  check("dump multi line", "|-" in "a\nb".toYaml)
  check("dump inf", ".inf" in Inf.toYaml)
  var tb = initOrderedTable[string, int]()
  tb["tiramisu"] = 6
  tb["cannoli"] = 12
  check("dump table", tb.toYaml == "tiramisu: 6\ncannoli: 12")
  check("dump int keys", parses(Table[int, string], "2: due").toYaml == "2: due")
  check("dump hash set", parses(HashSet[string], "[panna]").toYaml == "- panna")
  check("dump ordered set", parses(OrderedSet[string], "[panna, cacao]").toYaml == "- panna\n- cacao")
  check("dump tuple", ("babà", 3).toYaml == "- babà\n- 3")
  check("dump named tuple", (name: "torta", slices: 8).toYaml == "name: torta\nslices: 8")
  check("dump distinct", Grams(500).toYaml == "500")
  check("skipHook", Dessert(name: "babà", portions: 2).toYaml == "name: babà")
  echo "dump"

# the edges: found by an adversarial review (2026-12-22)
type
  Pie = object
    name: string
    case shape: Shape
    of round: diameter: int
    of square: label: string
  Tart = object
    case shape: Shape
    of round:
      a: int
      b: int
    of square:
      fruits: seq[string]
  Shop = object
    name: string
    city: Option[string]
    temp: float
block:
  # a branch's field before the discriminator would be lost (and on Nimony, read as another type)
  fails(Pie, "diameter: 1818845556\nshape: square", "Key 'diameter' comes before 'shape'")
  fails(Pie, "label: hello\nshape: square", "Key 'label' comes before 'shape'")
  check("common field first", parses(Pie, "name: a\nshape: square\nlabel: b").label == "b")
  check("same branch", parses(Pie, "diameter: 5\nshape: round").diameter == 5)
  # the new branch must not read the old one's bytes: on Nimony, two ints read as a seq would crash
  fails(Tart, "a: 1818845556\nb: 99999\nshape: square", "Key 'a' comes before 'shape'")
  check("seq branch", parses(Tart, "shape: square\nfruits: [fragole, lamponi]").fruits.len == 2)
  # a byte order mark is not part of the first key
  check("bom", parses(Shop, "\xEF\xBB\xBFname: a\ncity: b").name == "a")
  check("bom, column", validate("\xEF\xBB\xBFtemp: x", Shop).column == 7)
  # text that starts with null
  check("null island", parses(Shop, "city: Null Island").city == some("Null Island"))
  check("null, two lines", parses(Shop, "city: null\n  island").city == some("null island"))
  check("null", parses(Shop, "city: null # none").city.isNone)
  check("null first key", parses(Table[string, int], "null island: 1").getOrDefault("null island") == 1)
  check("null unknown", parses(Shop, "other: Null Island\nname: a").name == "a")
  # escapes
  check("surrogates", parses(string, "\"\\uD83D\\uDE00\"") == "😀")
  check("x is a code point", parses(string, "\"\\xE8\"") == "è")
  fails(string, "\"\\UFFFFFFFF\"", "not a Unicode character")
  fails(string, "\"\\uD83D\"", "not a Unicode character")
  check("escaped break", parses(string, "\"a\\\n\n  b\"") == "a\nb")
  check("escaped break, one", parses(string, "\"a\\\n  b\"") == "ab")
  # not yaml
  fails(Shop, "name: a\t# b", "Tabs are not allowed")
  fails(Shop, "name: ] a", "can't start with ']'")
  fails(Shop, "name: , a", "can't start with ','")
  fails(Shop, "name: |--\n  a", "after block scalar indicator")
  fails(Shop, "name: |12\n  a", "after block scalar indicator")
  fails(Shop, "\"name\":a", "Expected a space after the ':'")
  check("json style", parses(Shop, "{\"name\":\"a\"}").name == "a")
  fails(Shop, "name: a\x01b", "Invalid control character")
  fails(Shop, "name: a\xFFb", "Invalid UTF-8")
  fails(Shop, "<<: {name: x}", "Merge keys")
  fails(Shop, ": x", "Empty keys")
  # numbers
  for bad in ["nan", "inf", "Infinity", "_1", "1_", "1__0", "0x10"]:
    fails(Shop, "temp: " & bad, "Invalid float")
  fails(Shop, "temp: 1e999", "Float out of range")
  check("float", parses(Shop, "temp: 1_000.5").temp == 1000.5)
  fails(int, "1_", "Invalid integer")
  # table keys are read once
  check("char keys", parses(Table[char, int], "\"'\": 1\n\"#\": 2\n\" \": 3").len == 3)
  # what toYaml writes reads back
  for s in ["...", "... a", "\n  x\ny", "null a", "~ a", "\xEF\xBB\xBFa", "a\u0085b", "a\u2028", "a\n", "😀"]:
    check("round trip " & s, parses(string, s.toYaml) == s)
    let t = Shop(name: s, city: some(s))
    let back = parses(Shop, t.toYaml)
    check("round trip in an object " & s, back.name == s and back.city == some(s))
  check("last newline", "a\n".toYaml == "|\n  a\n")
  echo "edges"

if failures == 0:
  echo "ok"
else:
  echo failures, " failures"
  quit(1)
