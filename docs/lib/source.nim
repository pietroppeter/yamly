## yammy's own source on a page, read when the page is built, so it can't drift from the code.
## - `nbSourceUpTo(file, prefix)` walks a file: it shows the lines from where the last call
##   stopped up to the next line that starts with `prefix`; `nbSourceToEnd(file)` shows the rest.
##   `checkWalked()` fails the build if a walked file was not shown to its end.
## - `nbSourceDecl(file, prefix, containing)` shows one top-level declaration (an excerpt).
## Files are paths in the repository, like "src/yammy/parse.nim".
import std/[os, strutils, tables]
import nimib
import blocks

const repoDir = currentSourcePath().parentDir.parentDir.parentDir
const blobUrl = "https://github.com/pietroppeter/yammy/blob/master/"

var
  cache: Table[string, seq[string]]
  cursor: Table[string, int]

proc sourceLines(file: string): seq[string] =
  ## the lines of a file of the repository, like "src/yammy/parse.nim"
  if file notin cache:
    cache[file] = readFile(repoDir / file).strip(leading = false).splitLines
  cache[file]

func lang(file: string): string =
  ## the highlighting of a file: Nim, YAML, or none (shell, Markdown)
  case file.splitFile.ext
  of ".nim", ".nims", ".nimble": "nim"
  of ".yml", ".yaml": "yaml"
  else: "text"

proc sourceHtml(file: string, first, last: int): string =
  ## lines first..last (0-based) of `file` as a highlighted code block with its caption
  let lines = sourceLines(file)
  let code = lines[first .. last].join("\n")
  let where = if first == last: "line " & $(first + 1) else: "lines " & $(first + 1) & "–" & $(last + 1)
  "<figure class=\"src\"><figcaption><a href=\"" & blobUrl & file & "#L" & $(first + 1) & "-L" &
    $(last + 1) & "\">" & file.extractFilename & "</a> · " & where &
    "</figcaption><pre><code class=\"language-" & lang(file) & "\">" & esc(code) & "</code></pre></figure>"

proc trimmed(lines: seq[string], first, last: int): int =
  ## `last`, without the blank lines before it
  result = last
  while result > first and lines[result].strip.len == 0:
    dec result

proc upTo(file, prefix: string): string =
  let lines = sourceLines(file)
  let first = cursor.getOrDefault(file, 0)
  var stop = first + 1
  while stop < lines.len and not lines[stop].startsWith(prefix):
    inc stop
  doAssert stop < lines.len, file & ": no line starting with '" & prefix & "' after line " & $(first + 1)
  cursor[file] = stop
  sourceHtml(file, first, trimmed(lines, first, stop - 1))

proc toEnd(file: string): string =
  let lines = sourceLines(file)
  let first = cursor.getOrDefault(file, 0)
  cursor[file] = lines.len
  sourceHtml(file, first, lines.len - 1)

proc decl(file, prefix, containing: string): string =
  let lines = sourceLines(file)
  var i = 0
  while i < lines.len:
    if not lines[i].startsWith(prefix):
      inc i
      continue
    var stop = i + 1
    # a declaration goes on while lines are indented, blank, or the else/elif of a `when`
    while stop < lines.len and (lines[stop].len == 0 or lines[stop][0] == ' ' or
        lines[stop].startsWith("else") or lines[stop].startsWith("elif")):
      inc stop
    if containing.len == 0 or containing in lines[i ..< stop].join("\n"):
      return sourceHtml(file, i, trimmed(lines, i, stop - 1))
    i = stop
  doAssert false, file & ": no declaration starting with '" & prefix & "' containing '" &
    containing & "'"

template nbSourceUpTo*(file, prefix: string) =
  ## the next part of `file`, up to the line that starts with `prefix`
  nbRawHtml upTo(file, prefix)

template nbSourceToEnd*(file: string) =
  ## the rest of `file`
  nbRawHtml toEnd(file)

template nbSourceDecl*(file, prefix: string, containing = "") =
  ## the first top-level declaration of `file` that starts with `prefix` (and has `containing`)
  nbRawHtml decl(file, prefix, containing)

proc checkWalked*() =
  ## every walked file was shown to its last line
  for file, at in cursor:
    doAssert at == sourceLines(file).len, file & ": the page stops at line " & $(at + 1) &
      " of " & $sourceLines(file).len
