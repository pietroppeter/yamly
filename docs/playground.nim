## The live parts of the docs: yammy compiled with `nim js`, run in the page.
## - every `figure.checker`: type YAML, pick the Nim type it must fit (and strict mode), and see
##   it parsed (dumped back with toYaml) or the issue, with the line and a caret;
## - `#form-editor`: a form generated from a Nim type, kept in sync with its YAML.
## Built by the pages (blocks.nim, `nbPlaygroundScript`): nim js -d:release playground.nim
import std/[dom, options, strutils, json, tables]
import yammy

type
  Dependency = object
    name: string
    version: Option[string]
  Package = object
    name: string
    version: string
    tags: seq[string]
    dependencies: seq[Dependency]
  Server = object
    host: string
    port: int
    debug: bool
    allowed: seq[string]
  Post = object
    title: string
    date: string
    tags: seq[string]
    draft: bool

proc check(kind, src: string, strict: bool): (bool, string) =
  ## (valid, what to show): the value dumped back, or the issue
  var e = YamlIssue()
  var shown = ""
  case kind
  of "package":
    let v = src.fromYaml(Package, e, strict)
    shown = v.toYaml
  of "server":
    let v = src.fromYaml(Server, e, strict)
    shown = v.toYaml
  of "post":
    var body = ""
    let v = src.fromFrontMatter(Post, body, e, strict)
    shown = v.toYaml & "\n# and the body (" & $body.splitLines.len & " lines) starts with:\n# " &
      body.strip.splitLines[0]
  else:
    let v = src.fromYaml(JsonNode, e)
    shown = if v.isNil: "null" else: v.pretty
  if e.msg.len > 0: (false, $e) else: (true, shown)

const samples = {
  "package": "name: yammy\nversion: 0.1.0\ntags: [yaml, nim]\ndependencies:\n  - name: nim\n    version: \">= 1.6.0\"\n  - name: jsony\n",
  "server": "host: 0.0.0.0\nport: eighty   # try 80\ndebug: no     # try false\nallowed:\n  - NO\n  - SE\n",
  "post": "---\ntitle: Candy YAML\ndate: 2026-12-21\ntags: [nim, yaml]\ndraft: false\n---\n# Candy YAML\n\nThe post itself, in Markdown.\n",
  "json": "countries: [GB, NO]   # NO stays a string\nversion: 1.10\nhex: 0x10\nempty:\n",
  "typo": "name: yammy\nvresion: 0.1.0   # strict mode catches this\ntags: [yaml, nim]\n",
  "dup": "host: localhost\nport: 80\nport: 8080\n"}.toTable

proc child(f: Element, cls: string): Element = f.querySelector(("." & cls).cstring)

proc wire(f: Element) =
  let
    ta = TextAreaElement(f.child("pg-yaml"))
    sel = InputElement(f.child("pg-type"))   # a <select>: only .value is used
    box = InputElement(f.child("pg-strict-box"))
    res = f.child("pg-out")
    badge = f.child("pg-badge")
  proc run() =
    let (ok, text) = check($sel.value, $ta.value, box.checked)
    res.textContent = text.cstring
    badge.textContent = (if ok: "🍬 valid" else: "🚫 not valid").cstring
    badge.className = (if ok: "pg-badge ok" else: "pg-badge bad").cstring
    res.className = (if ok: "pg-out ok" else: "pg-out bad").cstring
  proc load() =
    let sample = $f.getAttribute("data-sample")   # the first sample, then the type's own
    ta.value = samples[if sample.len > 0: sample else: $sel.value].cstring
    run()
  ta.addEventListener("input", proc (e: Event) = run())
  box.addEventListener("change", proc (e: Event) = run())
  sel.addEventListener("change", proc (e: Event) =
    f.setAttribute("data-sample", "")
    load())
  load()

for f in document.querySelectorAll("figure.checker"):
  wire(f)

# ---------------------------------------------------------------- a form from a Nim type
# The form is generated from the type at compile time (fieldPairs): an enum becomes a select,
# a bool a checkbox, an int a number input, an Option an input that may stay empty, a nested
# object a fieldset, a seq[string] one line per entry. Form and YAML edit each other.

type
  Mode = enum development, staging, production
  LogLevel = enum debug, info, warning, error
  Database = object
    host: string
    port: int
    ssl: bool
  AppConfig = object
    name: string
    mode: Mode
    logLevel: LogLevel
    workers: int
    timeout: float
    maintenance: bool
    contact: Option[string]
    database: Database
    allowedHosts: seq[string]

func fid(path: string): string = "f" & path.replace('.', '-')

proc render[T](v: T, path, label: string): string =
  let id = fid(path)
  let lab = "<label for=\"" & id & "\">" & label & "</label>"
  when T is Option:
    result = "<div class=\"ff\">" & lab & "<input id=\"" & id & "\" type=\"text\" placeholder=\"(empty: none)\"><small>Option</small></div>"
  elif T is object:
    result = "<fieldset><legend>" & label & "</legend>"
    for k, x in v.fieldPairs:
      result.add render(x, path & "." & k, k)
    result.add "</fieldset>"
  elif T is bool:
    result = "<div class=\"ff ff-check\"><input id=\"" & id & "\" type=\"checkbox\">" & lab & "</div>"
  elif T is enum:
    result = "<div class=\"ff\">" & lab & "<select id=\"" & id & "\">"
    for e in T:
      result.add "<option value=\"" & $e & "\">" & $e & "</option>"
    result.add "</select><small>enum</small></div>"
  elif T is SomeInteger:
    result = "<div class=\"ff\">" & lab & "<input id=\"" & id & "\" type=\"number\" step=\"1\" inputmode=\"numeric\"><small>int</small></div>"
  elif T is SomeFloat:
    result = "<div class=\"ff\">" & lab & "<input id=\"" & id & "\" type=\"number\" step=\"any\" inputmode=\"decimal\"><small>float</small></div>"
  elif T is string:
    result = "<div class=\"ff\">" & lab & "<input id=\"" & id & "\" type=\"text\"></div>"
  elif T is seq[string]:
    result = "<div class=\"ff\">" & lab & "<textarea id=\"" & id & "\" rows=\"3\"></textarea><small>one per line</small></div>"

proc inp(path: string): InputElement = InputElement(document.getElementById(fid(path).cstring))

proc fill[T](v: T, path: string) =
  ## object → form
  when T is Option:
    inp(path).value = (if v.isSome: $v.get else: "").cstring
  elif T is object:
    for k, x in v.fieldPairs: fill(x, path & "." & k)
  elif T is bool: inp(path).checked = v
  elif T is seq[string]: inp(path).value = v.join("\n").cstring
  else: inp(path).value = ($v).cstring

proc read[T](v: var T, path: string) =
  ## form → object (a value that doesn't parse keeps the old one)
  let s = when T is object and not (T is Option): "" else: $inp(path).value
  when T is Option:
    v = (if s.strip.len == 0: none(typeof(v.get)) else: some(s))
  elif T is object:
    for k, x in v.fieldPairs: read(x, path & "." & k)
  elif T is bool: v = inp(path).checked
  elif T is enum: v = parseEnum[T](s)
  elif T is SomeInteger:
    try: v = T(parseInt(s)) except ValueError: discard
  elif T is SomeFloat:
    try: v = parseFloat(s) except ValueError: discard
  elif T is string: v = s
  elif T is seq[string]:
    v = @[]
    for line in s.splitLines:
      if line.strip.len > 0: v.add line.strip

let form = document.getElementById("fe-form")
if form != nil:
  var cfg = AppConfig(name: "candy-shop", mode: staging, logLevel: info, workers: 4, timeout: 2.5,
    database: Database(host: "db.local", port: 5432, ssl: true), allowedHosts: @["shop.example", "NO.example"])
  let fy = TextAreaElement(document.getElementById("fe-yaml"))
  let fstate = document.getElementById("fe-state")
  form.innerHTML = render(cfg, "", "AppConfig").cstring

  proc state(ok: bool, text: string) =
    fstate.textContent = text.cstring
    fstate.className = (if ok: "pg-badge ok" else: "pg-badge bad").cstring

  proc fromForm(e: Event) =
    read(cfg, "")
    fy.value = cfg.toYaml.cstring
    state(true, "🍬 form → YAML")

  proc fromYamlText(e: Event) =
    var issue = YamlIssue()
    let v = ($fy.value).fromYaml(AppConfig, issue, strict = true)
    if issue.msg.len == 0:
      cfg = v
      fill(cfg, "")
      state(true, "🍬 YAML → form")
    else:
      state(false, "🚫 line " & $issue.line & ": " & issue.msg)

  form.addEventListener("input", fromForm)
  form.addEventListener("change", fromForm)
  fy.addEventListener("input", fromYamlText)
  fill(cfg, "")
  fy.value = cfg.toYaml.cstring
  state(true, "🍬 in sync")
