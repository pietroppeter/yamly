# The docs' dependencies (deps.sh, YAMMY_DEPS, default docs/deps) and yammy from this repository.
import std/os
let deps = getEnv("YAMMY_DEPS", thisDir() / "deps")
for d in ["tabelline", "nimib", "fusion", "markdown", "parsetoml", "jsony", "zippy"]:
  switch("path", deps / d / "src")
switch("path", thisDir() / ".." / "src")
switch("path", thisDir() / "lib")
switch("path", thisDir() / "review")   # the review mode, see review/README.md
switch("hints", "off")
