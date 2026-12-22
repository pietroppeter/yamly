## Build-time highlighting of the Markdown code fences of a page (`nbCode` blocks are already
## highlighted by nimib): ```nim with nimib's own highlighter, ```yaml with the small one below.
## Both write hljs-* classes, coloured by style.nim. Other fences (```text) stay plain.
import std/strutils
import nimib/highlight as nh

func esc(s: string): string = s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"))
func unesc(s: string): string =
  s.multiReplace(("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&"))

func span(cls, s: string): string = "<span class=\"hljs-" & cls & "\">" & esc(s) & "</span>"

func scalar(v: string): string =
  ## a value: quoted string, literal, number, or plain text; a trailing comment
  var i = 0
  result = ""
  while i < v.len:
    let c = v[i]
    if c in {'"', '\''}:
      var j = i + 1
      while j < v.len and v[j] != c:
        if c == '"' and v[j] == '\\': inc j
        inc j
      result.add span("string", v[i .. min(j, v.len - 1)])
      i = j + 1
    elif c == '#' and (i == 0 or v[i - 1] == ' '):
      result.add span("comment", v[i .. ^1])
      return
    else:
      var j = i
      while j < v.len and v[j] notin {'"', '\'', '#', ',', '[', ']', '{', '}'}: inc j
      if j == i: inc j
      let word = v[i ..< j]
      let w = word.strip
      if w in ["true", "false", "True", "False", "TRUE", "FALSE", "null", "Null", "NULL", "~"]:
        result.add word.replace(w, span("literal", w))
      elif w.len > 0 and (w[0] in Digits or (w.len > 1 and w[0] in {'-', '+', '.'} and w[1] in Digits)) and
          w.allCharsInSet(HexDigits + {'.', '_', '-', '+', 'x', 'o', 'e', 'E'}):
        result.add word.replace(w, span("number", w))
      else:
        result.add esc(word)
      i = j

func highlightYaml*(code: string): string =
  let lines = code.split('\n')
  for n, line in lines:
    if n > 0: result.add '\n'
    var i = 0
    while i < line.len and line[i] == ' ': inc i
    result.add line[0 ..< i]
    if line.strip in ["---", "..."]:
      result.add span("meta", line[i .. ^1]); continue
    while i + 1 < line.len and line[i] == '-' and line[i + 1] == ' ':
      result.add span("bullet", "-") & " "
      inc i, 2
    let rest = line[i .. ^1]
    if rest.startsWith("#"):
      result.add span("comment", rest); continue
    # a key: up to ": " or a final ":", outside quotes and flow collections
    var k = -1
    if rest.len > 0 and rest[0] notin {'[', '{', '"', '\''}:
      let p = rest.find(": ")
      if p > 0: k = p
      elif rest.endsWith(":") and '#' notin rest: k = rest.len - 1
    elif rest.len > 0 and rest[0] in {'"', '\''}:
      let q = rest.find(rest[0], 1)
      if q > 0 and q + 1 < rest.len and rest[q + 1] == ':': k = q + 1
    if k > 0:
      result.add span("attr", rest[0 ..< k]) & ":" & scalar(rest[k + 1 .. ^1])
    else:
      result.add scalar(rest)

proc highlightFences*(html: string): string =
  ## highlights every `<pre><code class="language-nim|yaml">` of the page
  result = html
  for lang in ["nim", "yaml"]:
    let open = "<pre><code class=\"language-" & lang & "\">"
    var at = result.find(open)
    while at >= 0:
      let s = at + open.len
      let e = result.find("</code></pre>", s)
      let code = unesc(result[s ..< e])
      let hl = if lang == "nim": nh.highlightNim(code) else: highlightYaml(code)
      let repl = "<pre><code class=\"language-" & lang & " hljs\">" & hl
      result = result[0 ..< at] & repl & result[e .. ^1]
      at = result.find(open, at + repl.len)
