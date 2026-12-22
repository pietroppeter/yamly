## Performance: yammy next to the other YAML libraries of Nim and Python, from bench/results.json.
import std/[json, os, strutils, strformat, math]
import nimib, tabelline, tabelline/nimib
import site, blocks, toc

initPage("performance", "Performance")

let bench = parseFile(currentSourcePath().parentDir.parentDir / "bench" / "results.json")

nbText: """
# <em>Performance</em>
"""

nbLede: """
yammy reads configuration files, front matter and manifests: speed is not the point. But it must
not be slow by accident. Here it is next to the other YAML libraries of Nim and the usual ones of
Python, on the same data, plus a check that nothing in it is quadratic.
"""

proc res(lib, input, kind: string): JsonNode =
  for r in bench["results"]:
    if r["lib"].getStr == lib and r["input"].getStr == input and r["kind"].getStr == kind:
      return r
  nil

proc ms(lib, input, kind: string): float =
  let r = res(lib, input, kind)
  if r == nil: NaN else: r["ms"].getFloat

proc times(x: float): string =
  ## how many times yammy's time
  if x < 10: &"{x:.1f}×" else: $int(round(x)) & "×"

let
  yt = ms("yammy", "recipes", "typed")
  yu = ms("yammy", "recipes", "untyped")
  pyc = ms("PyYAML (C)", "recipes", "untyped")
  sy = ms("strictyaml", "recipes", "typed")
  ot = ms("openparser", "recipes", "typed")

nbTldr(&"""
- Reading 657 KB of YAML into Nim types takes yammy {int(round(yt))} ms: about as fast as std/json reads
  the same data as JSON, and faster than NimYAML. openparser, since 0.4.11, is faster still
  ({int(round(ot))} ms).
- Python's PyYAML with its C loader takes {int(round(pyc))} ms for the same file ({times(pyc / yu)} yammy's
  time for the same untyped result), and strictyaml, the closest to yammy in spirit,
  {int(round(sy / 1000))} seconds.
- Four times the input takes about four times as long, also for one-line flow collections and
  mappings with thousands of keys.
""")

nbTocHere

nbText: """
## The data

- **recipes**: 2,000 recipes of a bakery, 657 KB of block-style YAML (and 606 KB of the same
  data as JSON, for std/json). Each has a name, an enum, a float, an int, a bool, a list of
  ingredients and a quoted note. Made by `bench/data.nim`.
- **languages**: GitHub's [`languages.yml`](https://github.com/github-linguist/linguist/blob/main/lib/linguist/languages.yml),
  172 KB of real YAML, about 10,000 lines.

Times are in milliseconds (less is better); "× yammy" is how many times yammy's time it is.
Each time is the median of the runs that fit in about one second (at least five; for Python,
at least three). The Nim benchmark runs three times and the fastest of each is kept: the machine
is shared, and a busy neighbour can make one round half again as slow.
"""

type Row = tuple[lib, ms, rel: string]

proc table(input, kind: string, libs: openArray[(string, string)]): Tabella =
  let base = ms("yammy", input, kind)
  var rows: seq[Row]
  for (lib, lang) in libs:
    let r = res(lib, input, kind)
    if r == nil: continue
    let t = r["ms"].getFloat
    rows.add (lib & ", *" & lang & "*", &"{t:.1f}",
      (if lib == "yammy": "1×" else: times(t / base)))
  tabella(rows):
    optCssTheme()
    optRowStriping()
    colsLabel {"lib": "Library", "ms": "ms", "rel": "× yammy"}
    colsAlign(alRight, cols("ms", "rel"))
    fmtMarkdown cols("lib")

nbText: """
## Into types

Reading the recipes straight into `seq[Recipe]`. For std/json, `parseJson(...).to(seq[Recipe])` on
the JSON version; for Python, strictyaml with the schema written out (`Seq(Map({...}))`).
"""

nbTable table("recipes", "typed", [("yammy", "Nim"), ("std/json + to", "Nim (JSON)"),
  ("openparser", "Nim"), ("NimYAML", "Nim"), ("strictyaml", "Python")])

nbText: """
yammy has nothing in between: no tokens, no events, no tree. The `parseHook` of each type reads
its own text. openparser does have tokens, and since 0.4.11 it is faster anyway: its author
reworked the lexer after seeing these benchmarks (each token lexed once, fewer string copies,
token objects reused). yammy then got its own round of easy fixes, found by profiling with
callgrind: a third of its time went to allocating memory. Plain scalars are cut once instead of
cut and then stripped, a run of ordinary characters in a quoted string is copied at once, and
the keys seen in a mapping go into one list instead of two. That is 28% fewer instructions for
the same work, with a few lines changed.

## Without types

Reading into a generic tree: `JsonNode` for yammy, NimYAML and std/json, openparser's `YamlNode`,
and Python dictionaries and lists.
"""

nbTable table("recipes", "untyped", [("yammy", "Nim"), ("std/json", "Nim (JSON)"),
  ("NimYAML", "Nim"), ("openparser", "Nim"), ("PyYAML (C)", "Python + C"),
  ("PyYAML (Python)", "Python"), ("ruamel.yaml", "Python"), ("json (Python)", "Python + C (JSON)")])

nbNote(nkIdea, """
openparser 0.4.10 was slow into its own tree: the time grew with the square of the length of a
sequence (5,000 lines of recipes took 41 ms, 10,000 took 139 ms, 20,000 took 528 ms), and these
recipes took 1.2 seconds. Its author fixed it in 0.4.11, after this page showed it: now 5,000,
10,000 and 20,000 lines take 9, 13 and 22 ms. The same kind of accident yammy had on long flow
lines, before this page existed.
""")

nbText: """
### A real file

GitHub's `languages.yml`, into a generic tree:
"""

nbTable table("languages", "untyped", [("yammy", "Nim"), ("NimYAML", "Nim"), ("openparser", "Nim"),
  ("PyYAML (C)", "Python + C"), ("PyYAML (Python)", "Python"), ("ruamel.yaml", "Python")])

nbText: """
## Writing

The 2,000 recipes written back: as YAML by yammy (`toYaml`), NimYAML (`dump`) and PyYAML, and as
JSON by std/json and Python's json, for comparison.
"""

nbTable table("recipes", "dump", [("yammy", "Nim"), ("std/json", "Nim (JSON)"), ("NimYAML", "Nim"),
  ("PyYAML (C)", "Python + C"), ("json (Python)", "Python + C (JSON)")])

nbText: """
## Nothing quadratic

The first run of these benchmarks found two accidents in yammy. A one-line flow sequence of 40,000
numbers took 23 seconds, because the column of each entry was found by scanning back to the
start of the line. A mapping of 40,000 keys took 2.5 seconds, because duplicate keys were checked
against a list. Now the column is never needed inside a flow collection, and a mapping's keys go
into a hash table once there are more than 16.

Each shape below is read at 10,000 and at 40,000 entries; four times the input should take about
four times as long, never sixteen:
"""

proc scalingTable(): Tabella =
  type S = tuple[shape, t10, t40, ratio: string]
  var rows: seq[S]
  for r in bench["scaling"]:
    rows.add (r["scaling"].getStr, &"{r[\"ms10k\"].getFloat:.1f}", &"{r[\"ms40k\"].getFloat:.1f}",
      &"{r[\"ratio\"].getFloat:.1f}×")
  tabella(rows):
    optCssTheme()
    optRowStriping()
    colsLabel {"shape": "Shape", "t10": "10k, ms", "t40": "40k, ms", "ratio": "Ratio"}
    colsAlign(alRight, cols("t10", "t40", "ratio"))

nbTable scalingTable()

nbText: """
Collections can nest 200 levels deep: deeper is an error, not a stack overflow (nor the limit of 2000
calls of Nim's debug builds). CI fails if 8 times the input takes much more than 8 times as long
(`tests/corpus/linear.nim`).

## Run it yourself
"""

nbText(&"""
```text
sh bench/run.sh      # fetches the libraries (pinned), runs both benchmarks, writes bench/results.json
```

These numbers: {bench["date"].getStr}, {bench["cpu"].getStr} (one core), {bench["nim"].getStr},
`-d:release -d:danger`; Python {bench["python"].getStr}, PyYAML {bench["pyyaml"].getStr} (with
libyaml), ruamel.yaml {bench["ruamel"].getStr}. NimYAML 2.3.0 and openparser 0.4.11, at the
commits in `bench/run.sh` and `tests/corpus/fetch.sh`. The benchmarks are not run by CI: they take
about a minute, mostly in Python.
""")

finishPage
