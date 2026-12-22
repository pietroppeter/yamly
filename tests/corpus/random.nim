## Random documents and strings, checked against npm's `yaml` (a strict YAML 1.2 parser). It finds
## what the test suite misses, on the JavaScript backend:
## - what yammy reads, `yaml` must read too, to the same value;
## - what `toYaml` writes, both must read back to the string it came from.
## What yammy refuses is only counted: refusing is allowed.
##
## npm install --prefix tests/corpus yaml@2.9.1
## nim js -d:nodejs -d:release -r -p:src tests/corpus/random.nim [seed]
import std/[json, random, strutils]
import yammy

const docsToTry = 100_000
const stringsToTry = 30_000

{.emit: """
const Y = require("yaml");
// the value as JSON, with keys as they are written (`null: 1` has the key "null")
function plain(n) {
  if (n == null) return null;
  if (Y.isScalar(n)) return typeof n.value === "bigint" ? Number(n.value) : n.value;
  if (Y.isSeq(n)) return n.items.map(plain);
  if (!Y.isMap(n)) return "not in the dialect";
  const o = {};
  for (const p of n.items) o[p.key ? String(p.key.source ?? p.key.value ?? "") : ""] = plain(p.value);
  return o;
}
function readDocs(s) {
  const docs = Y.parseAllDocuments(s, {version: "1.2", schema: "core", logLevel: "silent"});
  if (!Array.isArray(docs)) return "[]";
  for (const d of docs) if (d.errors.length) return "error: " + d.errors[0].message.split("\n")[0];
  return JSON.stringify(docs.map(d => plain(d.contents)));
}
""".}
proc readDocs(s: cstring): cstring {.importc.}
proc argv(i: int): cstring {.importjs: "(process.argv[#] || '')".}

proc same(a, b: JsonNode): bool =
  ## equal, with ints equal to floats (JavaScript has one kind of number)
  if a.kind in {JInt, JFloat} and b.kind in {JInt, JFloat}: return a.getFloat == b.getFloat
  if a.kind != b.kind or a.len != b.len: return false
  case a.kind
  of JArray:
    for i in 0 ..< a.len:
      if not same(a[i], b[i]): return false
    true
  of JObject:
    for k, v in a:
      if not b.hasKey(k) or not same(v, b[k]): return false
    true
  else: a == b

proc noNulls(n: JsonNode): JsonNode =
  ## without the empty documents: yammy skips them
  result = newJArray()
  for e in n:
    if e.kind != JNull: result.add e

const
  yamlPieces = ["a", "b", " ", "  ", "\n", "\n", "\n  ", "\n    ", ": ", ":", "- ", "-", "#", " #",
    "'", "\"", "|", ">", "|-", ">+", "|2", "[", "]", "{", "}", ", ", ",", "? ", "1", "0x1", "null",
    "null ", "~", "true", "\\", "\\n", "\\x41", "\\\n", "---\n", "...\n", "%", "\t", ".5", "\r\n", "é"]
  textPieces = ["a", " ", "\n", "\n ", "\t", ":", "#", "-", "'", "\"", "|", ">", "\\", ".", "...", "1",
    "[", "]", ",", "?", "&", "*", "!", "%", "~", "è", "=", "<<", "null", "null ", "---", "_", "e",
    "0x", "\u0085", "\u2028", "\uFEFF", "\x7f", "\x01", "+", "no", "T", "00"]

proc make(pieces: openArray[string], most: int): string =
  for _ in 0 .. rand(most): result.add sample(pieces)

proc blank(s: string): string =
  ## without spaces and newlines
  s.multiReplace((" ", ""), ("\\n", ""))

let seed = try: parseInt($argv(2)) except ValueError: 1
randomize(seed)
var bad, read, refused = 0

proc wrong(what, input, got, want: string) =
  inc bad
  if bad <= 20:
    echo what, ": ", escape(input), "\n  yammy: ", got, "\n  yaml:  ", want

for _ in 1 .. docsToTry:
  let s = make(yamlPieces, 11)
  var err = YamlIssue()
  let docs = %s.fromYamlDocs(JsonNode, err)
  if err.msg.len > 0:
    inc refused
    continue
  inc read
  let theirs = $readDocs(cstring(s))
  if theirs.startsWith("error"):
    # (`yaml` takes `null:` and an empty key as the same key)
    if "Map keys must be unique" notin theirs: wrong("not YAML", s, $docs, theirs)
  elif "\\\n\n" in s or "\\\n \n" in s or "\\\n  \n" in s:
    discard # an empty line after an escaped line break: `yaml` drops it, the spec keeps it
  elif not same(docs.noNulls, parseJson(theirs).noNulls):
    # block strings of only spaces: parsers disagree on how many lines they have
    if not (('|' in s or '>' in s) and blank($docs.noNulls) == blank($parseJson(theirs).noNulls)):
      wrong("another value", s, $docs, theirs)

for _ in 1 .. stringsToTry:
  let s = make(textPieces, 5)
  let y = s.toYaml
  var err = YamlIssue()
  if y.fromYaml(string, err) != s: wrong("does not read back", s, $err, y.escape)
  let theirs = $readDocs(cstring(y))
  if theirs.startsWith("error") or parseJson(theirs) != %[s]: wrong("yaml reads something else", s, y.escape, theirs)
  let nested = %*{s: [s, {s: s}]}
  if nested.toYaml.fromYaml(JsonNode, err) != nested: wrong("does not read back, nested", s, $err, nested.toYaml.escape)

echo "seed ", seed, ": ", docsToTry, " documents (", read, " read, ", refused, " refused), ",
  stringsToTry, " strings, ", bad, " wrong"
if bad > 0: quit 1
