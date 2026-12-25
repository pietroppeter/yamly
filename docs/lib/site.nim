## What every page of the yammy docs shares: the list of pages, the header with the menu, the
## footer, and the finishing steps after nbSave (contents, highlighting).
## A page is `docs/<slug>.nim`; `nim r -d:release docs/build.nim` builds them all into docs/_site/.
import std/[os, json, strutils]
import nimib
import style, toc, highlight, review, blocks

const
  repo* = "https://github.com/pietroppeter/yammy"
  version* = "0.1.1"
  pages* = [
    ("index", "Tour"),
    ("dialect", "The dialect"),
    ("errors", "Errors & strict mode"),
    ("types", "Types & hooks"),
    ("frontmatter", "Front matter"),
    ("documents", "Several documents"),
    ("js", "In the browser"),
    ("compared", "Compared"),
    ("performance", "Performance"),
    ("nimony", "On Nimony"),
    ("inside", "How it works"),
    ("api", "API"),
    ("making", "How docs are made"),
    ("changelog", "Changelog"),
  ]

const candyFavicon* = """<link rel="icon" href="data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><text y='.9em' font-size='90'>🍬</text></svg>">"""
  ## the logo: the candy emoji, as the tab icon

let siteDir* = currentSourcePath().parentDir.parentDir / "_site"

func navToHtml(blk: JsonNode, nb: Nb): string =
  let here = nb.doc.context{"yammy_slug"}.getStr
  result = """<header class="site"><a class="brand" href="index.html">yammy <span>🍬</span></a><nav class="menu">"""
  for (slug, title) in pages:
    let cur = if slug == here: " aria-current=\"page\"" else: ""
    result.add "<a href=\"" & slug & ".html\"" & cur & ">" & title & "</a>"
  result.add "</nav></header>"

func footToHtml(blk: JsonNode, nb: Nb): string =
  "<footer class=\"site\">yammy " & version & " · <a href=\"" & repo & "\">GitHub</a> · " &
    "<a href=\"" & repo & "/blob/master/DIALECT.md\">DIALECT.md</a> · " &
    "<a href=\"changelog.html\">changelog</a> · made with " &
    "<a href=\"https://pietroppeter.github.io/nimib/\">nimib</a></footer>"

template initPage*(slug, pageTitle: string) =
  ## nbInit, then this page's file, title, style, header and footer
  nbInit
  nb.doc.filename = siteDir / slug & ".html"
  nb.title = pageTitle
  nb.useCandyStyle
  nb.doc.context["stylesheet"] = %(candyFavicon & nb.doc.context["stylesheet"].getStr)
  nb.doc.context["yammy_slug"] = %slug
  nb.backend.partials["header"] = navToHtml
  nb.backend.partials["footer"] = footToHtml
  nb.review(page = "yammy-docs/" & slug, source = "docs/" & slug & ".nim")
  # the ✎ Review button: select text, comment, export the notes to paste in chat

const search = "<meta name=\"claude:search\" content=\"The documentation of yammy, a Nim " &
  "library that reads a small, typed dialect of YAML straight into Nim types. Candy-coloured pages " &
  "with runnable examples, a live YAML checker and a form generated from a type, and an API reference.\">"

proc finish*(f: string) =
  ## after nbSave: the contents (if the page asked for them), the code fences highlighted,
  ## and a description for search right after the title
  if "<!-- yammy:toc -->" in readFile(f):
    addToc(f)
  var html = highlightFences(readFile(f))
  let t = html.find("</title>")
  if t >= 0: html.insert(search, t + 8)
  writeFile(f, html)

template finishPage* =
  ## the last line of every page
  nbPageSource
  nbSave
  finish(nb.doc.filename)
