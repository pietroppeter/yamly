#!/bin/sh
# Runs the benchmarks and writes bench/results.json (committed; the Performance page reads it),
# and the comparison, bench/compare.json (the Compared page reads it).
# Needs Python 3 with PyYAML (with libyaml), ruamel.yaml and strictyaml. Fetches the Nim
# libraries, pinned, into tests/corpus (NimYAML, via fetch.sh) and bench/deps (openparser).
set -e
here=$(cd "$(dirname "$0")" && pwd)
cd "$here/.."
sh tests/corpus/fetch.sh
get() { # dir repo commit
  [ -d "$1" ] && return
  git init -q "$1"
  git -C "$1" fetch -q --depth 1 "https://github.com/$2" "$3"
  git -C "$1" checkout -q FETCH_HEAD
}
get bench/deps/openparser openpeeps/openparser 3a577d9247622b62bcf05dc411f66d982470df82
get bench/deps/nimsimd guzba/nimsimd dd27017fbfd1c6c00d37776a8f5d322bf6c5a83b
nim r --hints:off bench/data.nim 2000
nim c -d:release -d:danger --hints:off -p:src -p:tests/corpus/nimyaml -d:openparser \
  -p:bench/deps/openparser/src -p:bench/deps/nimsimd/src -o:bench/deps/bench bench/bench.nim
nim c -d:release --hints:off -p:src -p:tests/corpus/nimyaml -p:bench/deps/openparser/src \
  -p:bench/deps/nimsimd/src -o:bench/deps/compare bench/compare.nim
bench/deps/compare > bench/compare.json
{ # the Nim benchmark three times (a shared machine is noisy): the fastest of each is kept
  for i in 1 2 3; do bench/deps/bench tests/corpus/real/languages.yml; done
  python3 bench/bench.py tests/corpus/real/languages.yml
} > bench/deps/lines.jsonl
python3 - <<PY
import json, platform, subprocess, datetime, yaml, ruamel.yaml
best = {}
for l in map(json.loads, open("bench/deps/lines.jsonl")):
  k = (l.get("lib"), l.get("input"), l.get("kind"), l.get("scaling"))
  if k not in best or l.get("ms", l.get("ms40k")) < best[k].get("ms", best[k].get("ms40k")):
    best[k] = l
lines = list(best.values())
cpu = next((l.split(":", 1)[1].strip() for l in open("/proc/cpuinfo") if l.startswith("model name")), platform.machine())
nim = subprocess.run(["nim", "-v"], capture_output=True, text=True).stdout.splitlines()[0]
out = {"date": datetime.date.today().isoformat(), "cpu": cpu, "nim": nim,
       "python": platform.python_version(), "pyyaml": yaml.__version__, "ruamel": ruamel.yaml.__version__,
       "results": [l for l in lines if "lib" in l], "scaling": [l for l in lines if "scaling" in l]}
json.dump(out, open("bench/results.json", "w"), indent=1)
print("bench/results.json:", len(out["results"]), "measures")
PY
