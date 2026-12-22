## Runs yammy on real YAML files (GitHub workflows, Kubernetes manifests, docker-compose files,
## GitHub's languages.yml), each read as JsonNode documents, and, when NimYAML is on the path
## (`-d:nimyaml`), compares with what NimYAML reads.
## - `same`: yammy reads it, and NimYAML reads the same (or isn't there to say).
## - `refused`: yammy refuses it, for a rule of the dialect (yts.nim's `rule`).
## - `wrong`: yammy reads a different value than NimYAML. Must not happen.
## - `odd`: a refusal that is not a rule of the dialect, or a crash. Must not happen.
## nim r -d:release [-d:nimyaml -p:<NimYAML>] tests/corpus/real.nim <dir>... [--report:file.json]
import std/[os, json, strutils, algorithm, tables]
import yammy
import yts
when defined(nimyaml):
  import yaml/tojson

type
  Outcome = enum same, refused, wrong, odd
  FileCase = object
    file: string
    docs: int
    outcome: Outcome
    reason, msg: string

proc check(file: string): FileCase =
  result = FileCase(file: file)
  let src = readFile(file)
  var err = YamlIssue()
  var docs: seq[JsonNode]
  try:
    docs = fromYamlDocs(src, JsonNode, err)
  except Exception as e:
    result.outcome = odd
    result.msg = $e.name & ": " & e.msg
    return
  if err.msg.len > 0:
    result.msg = $err
    result.reason = rule(err.msg)
    result.outcome = if result.reason.len > 0: refused else: odd
    return
  result.docs = docs.len
  result.outcome = same
  when defined(nimyaml):
    var want: seq[JsonNode]
    try:
      for d in loadToJson(src):
        if d.kind != JNull: want.add d
    except CatchableError as e:
      result.msg = "NimYAML refuses it: " & e.msg.splitLines[0]
      return
    var got: seq[JsonNode]
    for d in docs:
      if d.kind != JNull: got.add d
    if got.len != want.len:
      result.outcome = wrong
      result.msg = $got.len & " documents, NimYAML " & $want.len
      return
    for i in 0 ..< got.len:
      if not same(got[i], want[i]):
        result.outcome = wrong
        result.msg = "document " & $(i + 1) & " differs:\n  got  " & $got[i] & "\n  want " & $want[i]
        return

when isMainModule:
  var
    files: seq[string]
    report = ""
  for i in 1 .. paramCount():
    let a = paramStr(i)
    if a.startsWith("--report:"): report = a[9 .. ^1]
    elif dirExists(a):
      for f in walkDirRec(a):
        if f.endsWith(".yml") or f.endsWith(".yaml"): files.add f
    else: files.add a
  files.sort
  var
    cases: seq[FileCase]
    count: array[Outcome, int]
    reasons: CountTable[string]
    bad = 0
  for f in files:
    let c = check(f)
    cases.add c
    inc count[c.outcome]
    if c.outcome == refused: reasons.inc c.reason
    if c.outcome in {wrong, odd}:
      inc bad
      echo c.outcome, " ", f
      echo "  ", c.msg.replace("\n", "\n  ")
  echo files.len, " files: ", count
  reasons.sort
  for r, n in reasons: echo "  refused, ", r, ": ", n
  if report.len > 0:
    writeFile(report, pretty(%*{"files": files.len, "count": count, "list": cases}))
  if bad > 0: quit 1
