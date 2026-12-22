## The custom blocks of the yammy docs. Classes only: every style is in style.nim.
import std/[strformat, strutils, os, osproc, json]
import nimib, nimib/highlight

func esc*(s: string): string = s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;"))
proc inlineMd*(md: string): string = markdownToHtml(md).strip.replace("<p>", "").replace("</p>", "")

newNbBlock(NbLede):
  text: string
  toHtml:
    &"""<div class="lede">{markdownToHtml(blk.text)}</div>"""

template nbLede*(ttext: string) =
  ## The paragraph under the title.
  nb.add newNbLede(text = ttext)

newNbBlock(NbTldr):
  text: string
  toHtml:
    &"""<div class="tldr"><span class="tldr-label">The short version</span>{markdownToHtml(blk.text)}</div>"""

template nbTldr*(ttext: string) =
  ## The short version, in a wrapper: a Markdown list.
  nb.add newNbTldr(text = ttext)

type NoteKind* = enum
  nkIdea = "idea"         ## the point to take away
  nkSour = "sour"         ## something that bites
  nkNim = "nim"           ## the Nim side of it
  nkCareful = "careful"   ## a caveat, or what was not checked

func noteLabel(k: NoteKind): string =
  case k
  of nkIdea: "The idea"
  of nkSour: "Sour bit"
  of nkNim: "In Nim"
  of nkCareful: "Careful"

newNbBlock(NbNote):
  level: NoteKind
  text: string
  toHtml:
    &"""<aside class="note {blk.level}"><span class="note-label">{noteLabel(blk.level)}</span>{markdownToHtml(blk.text)}</aside>"""

template nbNote*(tkind: NoteKind, ttext: string) =
  ## A labelled aside: `nbNote(nkCareful, "...")`.
  nb.add newNbNote(level = tkind, text = ttext)

newNbBlock(NbYaml):
  caption: string
  yaml: string
  toHtml:
    &"""<figure class="yamldoc"><figcaption>{inlineMd(blk.caption)}</figcaption><pre><code class="language-yaml">{esc(blk.yaml)}</code></pre></figure>"""

template nbYaml*(tcaption, tyaml: string) =
  ## A YAML document shown as a little card (highlighted by tools/codeblocks.py).
  nb.add newNbYaml(caption = tcaption, yaml = tyaml)

newNbBlock(NbFold):
  title: string
  body: string    ## Markdown
  toHtml:
    &"""<details class="fold"><summary>{inlineMd(blk.title)}</summary>{markdownToHtml(blk.body)}</details>"""

template nbFold*(ttitle, tbody: string) =
  ## Something long, folded.
  nb.add newNbFold(title = ttitle, body = tbody)

type Choice* = object
  ## a Nim type the checker can check against, and its sample YAML
  value*, label*: string

newNbBlock(NbPlayground):
  choices: seq[Choice]
  sample: string
  strict: bool
  caption: string
  toHtml:
    var opts = ""
    for c in blk.choices:
      opts.add &"""<option value="{c.value}">{esc(c.label)}</option>"""
    let checked = if blk.strict: " checked" else: ""
    &"""<figure class="pg checker" data-sample="{blk.sample}"><div class="pg-bar"><select class="pg-type" aria-label="The Nim type it must fit">{opts}</select>
<label class="pg-strict"><input type="checkbox" class="pg-strict-box"{checked}> strict</label>
<span class="pg-badge"></span></div>
<textarea class="pg-yaml" rows="8" spellcheck="false" autocapitalize="off" autocomplete="off" aria-label="YAML to check"></textarea>
<pre class="pg-out"></pre>
<figcaption>{inlineMd(blk.caption)}</figcaption></figure>"""

template nbPlayground*(tchoices: seq[Choice], tsample: string, tstrict: bool, tcaption: string) =
  ## A live YAML checker: yammy compiled to JS (playground.nim, inlined by nbPlaygroundScript).
  ## `tsample` is the YAML it starts with (a key of playground.nim's samples, "" for the first type's).
  nb.add newNbPlayground(choices = tchoices, sample = tsample, strict = tstrict, caption = tcaption)

newNbBlock(NbCards):
  cards: seq[(string, string, string)]
  toHtml:
    var s = """<div class="cards">"""
    for (href, title, text) in blk.cards:
      s.add &"""<a class="card" href="{href}"><span class="card-title">{esc(title)}</span><span class="card-text">{inlineMd(text)}</span></a>"""
    s & "</div>"

template nbCards*(tcards: seq[(string, string, string)]) =
  ## Links to the other pages, as cards: (href, title, Markdown text).
  nb.add newNbCards(cards = tcards)

newNbBlock(NbFormEditor):
  caption: string
  toHtml:
    &"""<figure class="pg fe" id="form-editor"><div class="fe-cols"><div class="fe-form" id="fe-form"></div>
<div class="fe-side"><span class="pg-badge" id="fe-state"></span>
<textarea id="fe-yaml" rows="16" spellcheck="false" autocapitalize="off" autocomplete="off" aria-label="The same config as YAML"></textarea></div></div>
<figcaption>{inlineMd(blk.caption)}</figcaption></figure>"""

template nbFormEditor*(tcaption: string) =
  ## The form generated from a Nim type, beside its YAML (playground.nim wires it up).
  nb.add newNbFormEditor(caption = tcaption)

newNbBlock(NbScript):
  js: string
  toHtml:
    "<script>" & blk.js & "</script>"

template nbScript*(tjs: string) =
  ## Inline JavaScript at this point of the page (the playgrounds, compiled from Nim).
  nb.add newNbScript(js = tjs)

var pgCache: string

proc playgroundJs*(): string =
  ## playground.nim compiled with `nim js` (once per page build)
  if pgCache.len > 0: return pgCache
  let dir = currentSourcePath().parentDir.parentDir
  let js = getTempDir() / "yammy-playground.js"
  let (output, code) = execCmdEx("nim js -d:release --hints:off -o:" & js & " " & (dir / "playground.nim"))
  doAssert code == 0, output
  pgCache = readFile(js).replace("</script", "<\\/script")
  pgCache

template nbPlaygroundScript* =
  ## the script of every checker and form editor on the page: put it after the last one
  nbScript(playgroundJs())

newNbBlock(NbPageSource):
  file: string
  code: string
  toHtml:
    &"""<details class="fold page-source"><summary>The source of this page: <code>{esc(blk.file)}</code></summary><pre><code class="hljs nim">{highlightNim(blk.code)}</code></pre><p>The rest of what builds this site: <a href="making.html">How docs are made</a>.</p></details>"""

template nbPageSource* =
  ## The nimib source of this page, folded, at the end.
  let slug = nb.doc.context{"yammy_slug"}.getStr
  nb.add newNbPageSource(file = "docs/" & slug & ".nim",
    code = readFile(currentSourcePath().parentDir.parentDir / slug & ".nim"))
