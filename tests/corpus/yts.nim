## Runs yammy on the official YAML test suite (github.com/yaml/yaml-test-suite) and sorts every
## case into one outcome:
## - `same`: yammy reads the documents and gets the suite's JSON.
## - `refused`: valid YAML that yammy refuses, with the dialect rule it gives as reason.
##   A refusal that is not one of the rules (see `rule`) must not happen either.
## - `rejected`: invalid YAML that yammy refuses too (good).
## - `wrong`: yammy reads it and gets another value. Must not happen.
## - `accepted`: invalid YAML that yammy reads anyway. Must not happen.
## - `crash`: anything but a yammy error. Must not happen.
##
## nim r -d:release tests/corpus/yts.nim <data dir> <src dir> [report.json]
## where <data dir> is the suite's `data` branch and <src dir> the `src/` of its main branch
## (for the tags). `sh tests/corpus/fetch.sh` gets both. Exits with 1 if anything must not happen.
import std/[os, json, strutils, algorithm, tables, streams]
export json
import yammy

type
  Outcome = enum same, refused, rejected, wrong, accepted, crash
  Case = object
    id, name: string
    tags: seq[string]
    outcome: Outcome
    reason: string   ## the rule, for refused
    msg: string      ## yammy's message, or what differs

proc tagsOf(srcDir: string): Table[string, seq[string]] =
  ## the tags of every test, from the main branch's src/<id>.yaml (`tags: a b c`)
  for f in walkFiles(srcDir / "*.yaml"):
    for line in lines(f):
      let l = line.strip
      if l.startsWith("tags:"):
        result[f.splitFile.name] = l[5 .. ^1].splitWhitespace
        break

proc expected(file: string): seq[JsonNode] =
  ## the suite's JSON: one value per document, one after the other
  var s = newStringStream(readFile(file))
  for n in parseJsonFragments(s):
    result.add n

proc noNulls(s: seq[JsonNode]): seq[JsonNode] =
  ## yammy skips empty documents, the suite writes them as null: compare without them
  for n in s:
    if n.kind != JNull: result.add n

proc same*(a, b: JsonNode): bool =
  ## equal, with floats compared as floats (1.10 and 1.1) and ints equal to floats
  if a.kind in {JInt, JFloat} and b.kind in {JInt, JFloat}:
    return a.getFloat == b.getFloat
  if a.kind != b.kind: return false
  case a.kind
  of JArray:
    if a.len != b.len: return false
    for i in 0 ..< a.len:
      if not same(a[i], b[i]): return false
    true
  of JObject:
    if a.len != b.len: return false
    for k, v in a:
      if not b.hasKey(k) or not same(v, b[k]): return false
    true
  else: a == b

proc rule*(msg: string): string =
  ## the rule of the dialect behind a refusal, from yammy's message ("" if it is not one)
  if "anchors, aliases, tags and directives" in msg or "starting with '&'" in msg or
      "starting with '*'" in msg or "starting with '!'" in msg or "starting with '%'" in msg:
    "no anchors, aliases, tags or directives"
  elif "template placeholder" in msg: "templates are not YAML"
  elif "Complex mapping keys" in msg or "found '?' indicator" in msg or
      "can't be a mapping key" in msg or "Invalid mapping key starting with '['" in msg or
      "Invalid mapping key starting with '{'" in msg:
    "keys are scalars, on one line"
  elif "must be on one line" in msg or "Expected ':' after mapping key" in msg:
    "keys are scalars, on one line"
  elif "found ':' indicator" in msg or "Empty keys" in msg: "no empty keys"
  elif "Merge keys" in msg: "no merge keys"
  elif "needs braces" in msg: "mappings in flow sequences need braces"
  elif "Tabs are not allowed" in msg: "no tabs as whitespace"
  elif "Duplicate key" in msg: "no duplicate keys"
  elif "Block scalars are not allowed inside flow" in msg: "flow style holds no block scalars"
  else: ""

proc run(dir, id: string, tags: seq[string]): Case =
  result = Case(id: id, name: readFile(dir / "===").strip, tags: tags)
  let src = readFile(dir / "in.yaml")
  let valid = not fileExists(dir / "error")
  var docs: seq[JsonNode]
  var err = YamlIssue()
  try:
    docs = fromYamlDocs(src, JsonNode, err)
  except Exception as e:
    result.outcome = crash
    result.msg = $e.name & ": " & e.msg
    return
  if err.msg.len > 0:
    result.msg = $err
    if not valid:
      result.outcome = rejected
    else:
      result.outcome = refused
      result.reason = rule(err.msg)
    return
  if not valid:
    result.outcome = accepted
    return
  if not fileExists(dir / "in.json"):
    result.outcome = same # nothing to compare with (the suite has no JSON for it)
    result.msg = "no JSON in the suite"
    return
  let want = expected(dir / "in.json").noNulls
  let got = docs.noNulls
  var ok = want.len == got.len
  if ok:
    for i in 0 ..< want.len:
      if not same(got[i], want[i]): ok = false
  if ok:
    result.outcome = same
  else:
    result.outcome = wrong
    result.msg = "got " & $(%got) & ", want " & $(%want)

when isMainModule:
  let
    dataDir = paramStr(1)
    tags = tagsOf(paramStr(2))
    report = if paramCount() >= 3: paramStr(3) else: ""
  var cases: seq[Case]
  var ids: seq[string]
  for kind, path in walkDir(dataDir):
    if kind == pcDir and not path.extractFilename.startsWith(".") and path.extractFilename != "tags" and
        path.extractFilename != "name":
      ids.add path.extractFilename
  ids.sort
  for id in ids:
    let dir = dataDir / id
    if fileExists(dir / "in.yaml"):
      cases.add run(dir, id, tags.getOrDefault(id))
    else:
      var subs: seq[string]
      for kind, sub in walkDir(dir):
        if kind == pcDir: subs.add sub.extractFilename
      subs.sort
      for sub in subs:
        cases.add run(dir / sub, id & "/" & sub, tags.getOrDefault(id))
  var count: array[Outcome, int]
  var bad = 0
  for c in cases:
    inc count[c.outcome]
    if c.outcome in {wrong, accepted, crash} or c.outcome == refused and c.reason == "":
      echo c.outcome, " ", c.id, " (", c.name, ") ", c.tags.join(" ")
      echo "  ", c.msg.replace("\n", "\n  ")
    if c.outcome in {wrong, accepted, crash} or c.outcome == refused and c.reason == "": inc bad
  echo cases.len, " cases: ", count
  if report.len > 0:
    writeFile(report, pretty(%*{"cases": cases.len, "count": count, "list": cases}))
  if bad > 0: quit 1
