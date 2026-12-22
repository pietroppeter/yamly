## The live parts of the docs: yammy compiled with `nim js`, run in the page.
## - every `figure.checker`: type YAML, pick the Nim type it must fit (and strict mode), and see
##   it parsed (dumped back with toYaml) or the issue, with the line and a caret;
## - `#form-editor`: a form generated from a Nim type, kept in sync with its YAML.
## Built by the pages (blocks.nim, `nbPlaygroundScript`): nim js -d:release playground.nim
import std/[dom, options, strutils, json, tables]
import yammy

type
  Difficulty = enum easy, medium, hard
  Ingredient = object
    name: string
    grams: Option[int]
  Recipe = object
    name: string
    origin: string
    rest: string
    difficulty: Difficulty
    tags: seq[string]
    ingredients: seq[Ingredient]
  Shop = object
    name: string
    city: string
    seats: int
    open: bool
    shipsTo: seq[string]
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
  of "recipe":
    let v = src.fromYaml(Recipe, e, strict)
    shown = v.toYaml
  of "shop":
    let v = src.fromYaml(Shop, e, strict)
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
  "recipe": "name: Tiramisù\norigin: TV        # Treviso\nrest: 6:00        # a string: \"6:00\"\ndifficulty: easy\ntags: [dolce, no-bake]\ningredients:\n  - name: mascarpone\n    grams: 500\n  - name: savoiardi\n    grams: 300\n  - name: cocoa   # to taste\n",
  "shop": "name: Pasticceria Cova\ncity: Milano\nseats: otto   # try 8\nopen: sì      # try true\nshipsTo:\n  - IT\n  - NO          # Norway: a string, not false\n",
  "post": "---\ntitle: Cannoli siciliani\ndate: 2026-12-22\ntags: [Sicilia, ricotta]\ndraft: false\n---\n# Cannoli siciliani\n\nCrisp shells, sweet ricotta, candied orange.\n",
  "json": "shipsTo: [IT, NO]     # NO (Norway) is not false\npanettone: 1.10       # a float here: no type\nscoops: 0x3\nbiscotti:\n",
  "typo": "name: Tiramisù\ndifficutly: easy   # strict mode catches this\ntags: [dolce]\n",
  "dup": "name: Cova\nseats: 8\nseats: 12\n"}.toTable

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
  Season = enum winter, spring, summer, autumn
  Serving = enum cup, cone, brioche
  Machine = object
    model: string
    litres: int
    cleaned: bool
  Gelateria = object
    name: string
    season: Season
    serving: Serving
    scoops: int
    price: float
    open: bool
    note: Option[string]
    machine: Machine
    flavours: seq[string]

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
  var cfg = Gelateria(name: "Gelateria del Ponte", season: summer, serving: cone, scoops: 2,
    price: 3.5, open: true, machine: Machine(model: "Carpigiani", litres: 12, cleaned: true),
    flavours: @["pistacchio", "nocciola", "stracciatella"])
  let fy = TextAreaElement(document.getElementById("fe-yaml"))
  let fstate = document.getElementById("fe-state")
  form.innerHTML = render(cfg, "", "Gelateria").cstring

  proc state(ok: bool, text: string) =
    fstate.textContent = text.cstring
    fstate.className = (if ok: "pg-badge ok" else: "pg-badge bad").cstring

  proc fromForm(e: Event) =
    read(cfg, "")
    fy.value = cfg.toYaml.cstring
    state(true, "🍬 form → YAML")

  proc fromYamlText(e: Event) =
    var issue = YamlIssue()
    let v = ($fy.value).fromYaml(Gelateria, issue, strict = true)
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
