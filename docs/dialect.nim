## The dialect: DIALECT.md as a page (the one source of the spec), then the YAML document from
## hell read by yammy, as code that runs.
import std/[os, strutils, json]
import nimib
import yammy
import site, blocks, toc

initPage("dialect", "The yammy dialect")

let spec = readFile(currentSourcePath().parentDir.parentDir / "DIALECT.md")
let afterTitle = spec.find("\n## ")    # the page writes its own title and intro

nbText: """
# The <em>dialect</em>
"""

nbLede: """
What yammy reads, and what it refuses: the spec, as written in
[DIALECT.md](""" & repo & """/blob/master/DIALECT.md). At the end, the YAML document from hell,
read by yammy.
"""

nbTocHere

nbText: spec[afterTitle + 1 .. ^1]

nbText: """
## The document from hell, read by yammy

Ruud van Asseldonk's [*The yaml document from hell*](https://ruudvanasseldonk.com/2023/01/11/the-yaml-document-from-hell)
collects what YAML 1.1 parsers do to innocent-looking values. With a type, nothing is guessed:
"""

nbCode:
  type
    Config = object
      serverConfig: seq[string]
      geoblockRegions: seq[string]
      flushCache: seq[string]
      version: string
      port: int

  let hell = """
  server_config:
    - 22:22        # YAML 1.1: the number 1342 (base 60)
  geoblock_regions:
    - dk
    - fi
    - is
    - no           # YAML 1.1: false
    - se
  flush_cache:
    - on: [push]   # a mapping, not the string "on"
  version: 1.10    # YAML 1.1 and 1.2: the float 1.1
  port: 0o14       # octal, said so
  """
  try:
    echo hell.fromYaml(Config)
  except YamlError as e:
    echo e.msg

nbText: """
`flush_cache` holds a mapping where the type says strings, so the whole document is refused, at
the right place. Written as the strings it means, it reads:
"""

nbCode:
  let fixed = hell.replace("- on: [push]", "- \"on: [push]\"")
  let c = fixed.fromYaml(Config)
  echo c.serverConfig, " ", c.geoblockRegions[3], " ", c.version, " ", c.port

nbText: """
And with no type at all, as a `JsonNode`, plain scalars follow the YAML 1.2 core schema:
`no` and `22:22` stay strings, `1.10` is a float, because there is nothing else to go by.
"""

nbCode:
  echo fixed.fromYaml(JsonNode)

finishPage
