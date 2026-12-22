## The part of the test suite that runs on both compilers, Nim and Nimony, with plain
## asserts (Nimony has no unittest yet). Nim: `nim r tests/tboth.nim`;
## Nimony: `nimony c -r -p:src tests/tboth.nim`. Prints one line per group and "ok".
import std/[options, strutils]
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
  let p = md.fromFrontMatter(Page, body, e)
  check("front matter", e.msg == "" and p.title == "Candy" and p.tags == @["a", "b"])
  check("body", body == "# Candy\n\ntext\n")
  check("no front matter", "# just text".fromFrontMatter(Page, body, e).title == "" and
    e.msg == "" and body == "# just text")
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
  echo "dump"

if failures == 0:
  echo "ok"
else:
  echo failures, " failures"
  quit(1)
