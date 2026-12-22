"""Times Python's YAML libraries on the same data as bench.nim; one JSON line per measure.
python3 bench/bench.py <languages.yml>"""
import json, sys, time, statistics, pathlib
import yaml, ruamel.yaml, strictyaml as sy

here = pathlib.Path(__file__).parent
recipes_yaml = (here / "recipes.yaml").read_text()
recipes_json = (here / "recipes.json").read_text()
languages = pathlib.Path(sys.argv[1]).read_text()

def measure(lib, inp, kind, size, fn, budget=1.0):
    runs = []
    start = time.perf_counter()
    while len(runs) < 3 or (time.perf_counter() - start < budget and len(runs) < 200):
        t = time.perf_counter()
        fn()
        runs.append((time.perf_counter() - t) * 1000)
    ms = statistics.median(runs)
    print(json.dumps({"lib": lib, "input": inp, "kind": kind, "ms": ms,
                      "mbs": size / 1048576 / (ms / 1000), "runs": len(runs)}), flush=True)

size = len(recipes_yaml.encode())
lsize = len(languages.encode())
measure("PyYAML (C)", "recipes", "untyped", size, lambda: yaml.load(recipes_yaml, Loader=yaml.CSafeLoader))
measure("PyYAML (Python)", "recipes", "untyped", size, lambda: yaml.load(recipes_yaml, Loader=yaml.SafeLoader))
ry = ruamel.yaml.YAML(typ="safe", pure=True)
measure("ruamel.yaml", "recipes", "untyped", size, lambda: ry.load(recipes_yaml))
measure("json (Python)", "recipes", "untyped", len(recipes_json.encode()), lambda: json.loads(recipes_json))

schema = sy.Seq(sy.Map({"name": sy.Str(), "course": sy.Enum(["dolce", "gelato", "biscotto", "torta"]),
    "price": sy.Float(), "layers": sy.Int(), "vegetarian": sy.Bool(),
    "ingredients": sy.Seq(sy.Map({"name": sy.Str(), "grams": sy.Int()})), "notes": sy.Str()}))
measure("strictyaml", "recipes", "typed", size, lambda: sy.load(recipes_yaml, schema).data)

measure("PyYAML (C)", "languages", "untyped", lsize, lambda: yaml.load(languages, Loader=yaml.CSafeLoader))
measure("PyYAML (Python)", "languages", "untyped", lsize, lambda: yaml.load(languages, Loader=yaml.SafeLoader))
measure("ruamel.yaml", "languages", "untyped", lsize, lambda: ry.load(languages))

data = yaml.load(recipes_yaml, Loader=yaml.CSafeLoader)
measure("PyYAML (C)", "recipes", "dump", size, lambda: yaml.dump(data, Dumper=yaml.CSafeDumper))
measure("json (Python)", "recipes", "dump", len(recipes_json.encode()), lambda: json.dumps(data))
