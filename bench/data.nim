## The benchmark's own document: a pasticceria's recipes, the same data as YAML and as JSON.
## `nim r bench/data.nim <n>` writes bench/recipes.yaml and bench/recipes.json (not committed).
import std/[os, strutils, json]

type
  Course* = enum dolce, gelato, biscotto, torta
  Ingredient* = object
    name*: string
    grams*: int
  Recipe* = object
    name*: string
    course*: Course
    price*: float
    layers*: int
    vegetarian*: bool
    ingredients*: seq[Ingredient]
    notes*: string

const names = ["tiramisù", "cannolo", "cassata", "panettone", "sfogliatella", "babà", "pastiera",
  "zuppa inglese", "bonet", "panna cotta", "gianduiotto", "torrone"]
const things = ["mascarpone", "savoiardi", "caffè", "cacao", "ricotta", "zucchero", "farina",
  "uova", "burro", "nocciole", "mandorle", "pistacchio"]

proc recipe*(i: int): Recipe =
  result = Recipe(name: names[i mod names.len] & " " & $i, course: Course(i mod 4),
    price: float(i mod 97) / 4 + 2.5, layers: i mod 5, vegetarian: i mod 3 != 0,
    notes: "Ricetta numero " & $i & ": " & "a regola d'arte, ".repeat(1 + i mod 3) & "fine.")
  for k in 0 ..< 3 + i mod 4:
    result.ingredients.add Ingredient(name: things[(i + k) mod things.len], grams: 25 * (1 + (i * k) mod 20))

proc toYamlText(r: Recipe): string =
  ## written by hand, so the benchmark doesn't depend on yammy's dumper
  result = "- name: " & r.name & "\n  course: " & $r.course & "\n  price: " & $r.price &
    "\n  layers: " & $r.layers & "\n  vegetarian: " & $r.vegetarian & "\n  ingredients:\n"
  for ing in r.ingredients:
    result.add "    - name: " & ing.name & "\n      grams: " & $ing.grams & "\n"
  result.add "  notes: \"" & r.notes & "\"\n"

when isMainModule:
  let n = if paramCount() > 0: parseInt(paramStr(1)) else: 2000
  var y = ""
  var j = newJArray()
  for i in 0 ..< n:
    let r = recipe(i)
    y.add r.toYamlText
    j.add %r
  let dir = currentSourcePath().parentDir
  writeFile(dir / "recipes.yaml", y)
  writeFile(dir / "recipes.json", $j)
  echo n, " recipes: ", y.len div 1024, " KB of YAML, ", ($j).len div 1024, " KB of JSON"
