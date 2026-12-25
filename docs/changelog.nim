## The changelog: CHANGELOG.md as a page (the one source), with the contents of its releases.
import std/[os, strutils]
import nimib
import site, blocks, toc

initPage("changelog", "Changelog")

let log = readFile(currentSourcePath().parentDir.parentDir / "CHANGELOG.md")
let afterIntro = log.find("\n## ")    # the page writes its own title and intro

nbText: """
# The <em>changelog</em>
"""

nbLede: """
What changed in yammy, newest first, one section per release: the same text as
[CHANGELOG.md](""" & repo & """/blob/master/CHANGELOG.md), with each pull request (like #21)
linked.
"""

nbTocHere

func linkPulls(s: string): string =
  ## `#21` becomes a link to pull request 21
  var i = 0
  while i < s.len:
    if s[i] == '#' and i + 1 < s.len and s[i + 1] in Digits and (i == 0 or s[i - 1] in {' ', '('}):
      var j = i + 1
      while j < s.len and s[j] in Digits: inc j
      result.add "[#" & s[i + 1 ..< j] & "](" & repo & "/pull/" & s[i + 1 ..< j] & ")"
      i = j
    else:
      result.add s[i]
      inc i

nbText: linkPulls(log[afterIntro + 1 .. ^1]).multiReplace(
  ("](DIALECT.md)", "](dialect.html)"),
  ("](DECISIONS.md)", "](" & repo & "/blob/master/DECISIONS.md)"))

finishPage
