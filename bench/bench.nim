## Times yammy, NimYAML and std/json on the same data (bench/recipes.*, from data.nim) and on
## GitHub's languages.yml (172 KB of real YAML). Prints one JSON line per measure.
## nim r -d:release -d:danger -p:../src -p:<NimYAML> bench/bench.nim <languages.yml>
import std/[os, json, monotimes, times, algorithm, tables]
import yammy
import yaml, yaml/tojson
import data
when defined(openparser):
  import openparser/yaml as op

proc measure(name, input: string, kind: string, size: int, body: proc()) =
  ## the median of runs for at least ~1 second (and 5 runs at least)
  var runs: seq[float]
  let start = getMonoTime()
  while runs.len < 5 or (getMonoTime() - start).inMilliseconds < 1000 and runs.len < 200:
    let t = getMonoTime()
    body()
    runs.add float((getMonoTime() - t).inMicroseconds) / 1000
  runs.sort
  echo $(%*{"lib": name, "input": input, "kind": kind, "ms": runs[runs.len div 2],
    "mbs": float(size) / 1_048_576 / (runs[runs.len div 2] / 1000), "runs": runs.len})

let dir = currentSourcePath().parentDir
let recipesYaml = readFile(dir / "recipes.yaml")
let recipesJson = readFile(dir / "recipes.json")
let languages = readFile(paramStr(1))

# typed: straight into seq[Recipe]
measure("yammy", "recipes", "typed", recipesYaml.len) do ():
  doAssert fromYaml(recipesYaml, seq[Recipe]).len == 2000
measure("NimYAML", "recipes", "typed", recipesYaml.len) do ():
  var r: seq[Recipe]
  load(recipesYaml, r)
  doAssert r.len == 2000
when defined(openparser):
  measure("openparser", "recipes", "typed", recipesYaml.len) do ():
    doAssert op.parseYAML(YAML(recipesYaml), seq[Recipe]).len == 2000
measure("std/json + to", "recipes", "typed", recipesJson.len) do ():
  doAssert parseJson(recipesJson).to(seq[Recipe]).len == 2000

# untyped: a JsonNode tree
measure("yammy", "recipes", "untyped", recipesYaml.len) do ():
  doAssert fromYaml(recipesYaml, JsonNode).len == 2000
measure("NimYAML", "recipes", "untyped", recipesYaml.len) do ():
  doAssert loadToJson(recipesYaml)[0].len == 2000
when defined(openparser):
  measure("openparser", "recipes", "untyped", recipesYaml.len) do ():
    discard op.parseYAMLNode(YAML(recipesYaml))
measure("std/json", "recipes", "untyped", recipesJson.len) do ():
  doAssert parseJson(recipesJson).len == 2000

measure("yammy", "languages", "untyped", languages.len) do ():
  doAssert fromYamlDocs(languages, JsonNode)[0].len > 500
measure("NimYAML", "languages", "untyped", languages.len) do ():
  doAssert loadToJson(languages)[0].len > 500

when defined(openparser):
  measure("openparser", "languages", "untyped", languages.len) do ():
    discard op.parseYAMLStreamNodes(YAML(languages))

# writing: seq[Recipe] to YAML (yammy, NimYAML) and to JSON (std/json)
let recipes = fromYaml(recipesYaml, seq[Recipe])
measure("yammy", "recipes", "dump", recipesYaml.len) do ():
  doAssert recipes.toYaml.len > 0
measure("NimYAML", "recipes", "dump", recipesYaml.len) do ():
  doAssert blockOnlyDumper().dump(recipes).len > 0
measure("std/json", "recipes", "dump", recipesJson.len) do ():
  doAssert ($(%recipes)).len > 0

# scaling: 4 times the input should take about 4 times as long (not 16: nothing quadratic)
proc scaling(label: string, make: proc(n: int): string, read: proc(s: string)) =
  var ms: array[2, float]
  for k, n in [10_000, 40_000]:
    let s = make(n)
    var best = Inf
    for _ in 1 .. 5:
      let t = getMonoTime()
      read(s)
      best = min(best, float((getMonoTime() - t).inMicroseconds) / 1000)
    ms[k] = best
  echo $(%*{"scaling": label, "ms10k": ms[0], "ms40k": ms[1], "ratio": ms[1] / ms[0]})

proc flowLine(n: int): string =
  result = "["
  for i in 0 ..< n: result.add $i & ", "
  result.add "0]"
proc manyKeys(n: int): string =
  for i in 0 ..< n: result.add "k" & $i & ": " & $i & "\n"
proc blockSeq(n: int): string =
  for i in 0 ..< n: result.add "- " & $i & "\n"
proc manyDocs(n: int): string =
  for i in 0 ..< n: result.add "---\na: " & $i & "\n"
proc longLiteral(n: int): string =
  result = "s: |\n"
  for i in 0 ..< n: result.add "  line " & $i & "\n"
proc readInts(s: string) = discard fromYaml(s, seq[int])
proc readTable(s: string) = discard fromYaml(s, Table[string, int])
proc readDocs(s: string) = discard fromYamlDocs(s, JsonNode)
proc readStrings(s: string) = discard fromYaml(s, Table[string, string])

scaling("one-line flow sequence", flowLine, readInts)
scaling("mapping with many keys", manyKeys, readTable)
scaling("block sequence", blockSeq, readInts)
scaling("several documents", manyDocs, readDocs)
scaling("multi-line string", longLiteral, readStrings)
