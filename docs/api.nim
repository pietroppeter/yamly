## The API reference: every name yammy exports, from the source, kept up to date by CI.
## Names, kinds, signatures and lines come from `nim jsondoc`; the doc comments from the source
## itself, as written (Markdown), because jsondoc renders them as reStructuredText.
import std/[os, osproc, json, strutils, sequtils, tables]
import nimib
import site, blocks, toc

initPage("api", "yammy API")

let root = currentSourcePath().parentDir.parentDir

type Entry = object
  name, kind, module: string
  signatures: seq[string]
  doc: string
  line: int

proc docAt(lines: seq[string], line: int): string =
  ## the `##` comment right under the declaration at `line` (1-based), or ""
  var j = line
  while j < lines.len and j <= line + 4:
    let s = lines[j].strip
    if s.startsWith("##"): break
    if s.len == 0 or s.startsWith("proc ") or s.startsWith("template ") or s.startsWith("func ") or
        s.startsWith("when ") or s.startsWith("type ") or s.startsWith("macro "):
      return ""
    inc j
  var doc: seq[string]
  while j < lines.len and lines[j].strip.startsWith("##"):
    doc.add lines[j].strip[2 .. ^1].strip
    inc j
  doc.join("\n")

proc signature(code: string): string =
  ## Nim's signature without the effect pragmas, on one line
  result = code
  let p = result.find("{.")
  if p > 0 and not result.startsWith("template"): result = result[0 ..< p]
  result = result.splitLines.mapIt(it.strip).join(" ").replace("( ", "(").strip

proc entries(module: string): seq[Entry] =
  let src = root / "src" / "yammy" / module & ".nim"
  let outFile = getTempDir() / "yammy-" & module & ".json"
  let (msg, code) = execCmdEx("nim jsondoc --hints:off -o:" & outFile & " " & src)
  doAssert code == 0, msg
  let lines = readFile(src).splitLines
  var byName = initOrderedTable[string, Entry]()
  for e in parseFile(outFile)["entries"]:
    let name = e["name"].getStr
    let kind = e["type"].getStr.replace("sk", "").toLowerAscii
    let sig = if kind == "type": e["code"].getStr else: signature(e["code"].getStr)
    let doc = docAt(lines, e["line"].getInt)
    if name notin byName:
      byName[name] = Entry(name: name, kind: kind, module: module, line: e["line"].getInt)
    if sig notin byName[name].signatures:
      byName[name].signatures.add sig
    if byName[name].doc.len == 0: byName[name].doc = doc
  toSeq(byName.values)

let all = entries("parse") & entries("dump")
var shown: seq[string]

proc show(names: openArray[string], level = "###") =
  for n in names:
    for e in all:
      if e.name == n:
        shown.add n
        var s = level & " " & e.name.replace("`", "") & " <span class=\"api-kind\">" & e.kind &
          (if e.signatures.len > 1: " · " & $e.signatures.len & " overloads" else: "") & "</span>\n\n"
        s.add "```nim\n" & e.signatures.join("\n") & "\n```\n\n"
        if e.doc.len > 0: s.add e.doc & "\n\n"
        s.add "<small>[" & e.module & ".nim:" & $e.line & "](" & repo & "/blob/master/src/yammy/" &
          e.module & ".nim#L" & $e.line & ")</small>"
        nbText: s

nbText: """
# yammy <em>API</em>
"""

nbLede: """
Every name yammy exports, from the source (`import yammy` brings them all). The first sections
are what most programs use; the last two are for writing your own `parseHook` and `dumpHook`.
"""

nbTocHere

nbText: "## Reading YAML"
show ["fromYaml", "fromFrontMatter", "splitFrontMatter", "validate"]

nbText: "## Writing YAML"
show ["toYaml"]

nbText: "## Errors"
show ["YamlIssue", "YamlError", "`$`", "issueAt", "pathString"]

nbText: """
## For parse hooks

A `parseHook(y: var YamlParseContext, v: var T)` reads a `T` at the context's position. Most
hooks read a simpler type and convert it (see [Types & hooks](types.html#a-type-of-your-own-parsehook-and-dumphook));
the procs below are the parser's own building blocks.
"""
show ["YamlParseContext", "newYamlParseContext", "parseHook", "error", "errorTok", "errorAt",
  "YamlOwner", "unknownKey"]
show(all.filterIt(it.module == "parse" and it.name notin shown).mapIt(it.name).deduplicate, "####")

nbText: """
## For dump hooks

A `dumpHook(y: var YamlDumpContext, v: T)` appends `v` as YAML to `y.data`, at indentation `y.ind`.
"""
show ["YamlDumpContext", "dumpHook"]
show(all.filterIt(it.module == "dump" and it.name notin shown).mapIt(it.name).deduplicate, "####")

finishPage
