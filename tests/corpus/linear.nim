## Nothing quadratic: 8 times the input may not take more than 32 times as long (8 if linear,
## 64 if quadratic; the room is for noisy CI machines).
## nim r -d:release -p:src tests/corpus/linear.nim
import std/[json, monotimes, options, strutils, tables, times]
import yammy

type One = object
  a: int

var bad = 0
proc check(label: string, make: proc(n: int): string, read: proc(s: string)) =
  var ms: array[2, float]
  for k, n in [20_000, 160_000]:
    let s = make(n)
    var best = Inf
    for _ in 1 .. 5:
      let t = getMonoTime()
      read(s)
      best = min(best, float((getMonoTime() - t).inMicroseconds) / 1000)
    ms[k] = max(best, 0.05)
  let ratio = ms[1] / ms[0]
  echo label, ": ", formatFloat(ms[0], ffDecimal, 2), " ms, ", formatFloat(ms[1], ffDecimal, 2),
    " ms (", formatFloat(ratio, ffDecimal, 1), "x)"
  if ratio > 32: inc bad

proc lines(line: string): proc(n: int): string =
  result = proc(n: int): string = line.repeat(n)
proc keys(n: int): string =
  for i in 0 ..< n: result.add "k" & $i & ": 1\n"
proc tree(s: string) = discard s.fromYaml(JsonNode)

check("one-line flow sequence", proc(n: int): string = "[" & "a, ".repeat(n) & "]", tree)
check("flow sequence, a line each", proc(n: int): string = "[\n" & " a,\n".repeat(n) & "]", tree)
check("block sequence", lines("- a\n"), tree)
check("empty entries", lines("-\n"), tree)
check("sequence of null something", lines("- null x\n"),
  proc(s: string) = discard s.fromYaml(seq[Option[string]]))
check("many keys", keys, tree)
check("unknown keys", keys, proc(s: string) = discard s.fromYaml(One))
check("many documents", lines("---\na: 1\n"), proc(s: string) = discard s.fromYamlDocs(One))
check("plain string, many lines", proc(n: int): string = "a: x" & "\n  y".repeat(n), tree)
check("quoted string, many lines", proc(n: int): string = "a: \"" & "x\n  ".repeat(n) & "\"", tree)
check("block string", proc(n: int): string = "a: >\n" & "  x\n\n".repeat(n), tree)
check("one long word", proc(n: int): string = "a: " & "null ".repeat(n), tree)
if bad > 0:
  echo bad, " slower than linear"
  quit 1
