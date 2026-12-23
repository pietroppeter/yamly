version     = "0.1.1"
author      = "Pietro Peterlongo"
description = "sweet typed yaml dialect without hell: yaml straight into your Nim types (jsony style)"
license     = "MIT"

srcDir = "src"

requires "nim >= 1.6.0"

task testjs, "runs the tests with the JS backend (needs node)":
  for f in listFiles("tests"):
    if f.endsWith(".nim") and f[6 .. ^1].startsWith("t"):
      exec "nim js -d:nodejs --hints:off -r " & f
