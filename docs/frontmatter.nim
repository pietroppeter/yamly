## Front matter: the YAML at the top of a Markdown file, into a type.
import std/strutils
import nimib
import yammy
import site, blocks, toc

initPage("frontmatter", "Front matter")

nbText: """
# <em>Front</em> matter
"""

nbLede: """
Blogs, static sites and notes keep metadata at the top of a Markdown file, between two `---`
lines. yammy reads it into a type, gives you the rest of the file, and reports errors with the
lines of the whole file.
"""

nbTocHere

nbText: """
## Reading it

`splitFrontMatter` parses the YAML between a first line `---` and the next line `---` (or `...`),
and returns it with the body, what follows. The result is a named tuple: unpack it, or use
`.meta` and `.body`. `fromFrontMatter` gives only the metadata.
"""

nbCode:
  import yammy

  type
    Post = object
      title: string
      date: string
      tags: seq[string]
      draft: bool

  let md = """
  ---
  title: Cannoli
  date: 2026-12-22
  tags: [Sicily, ricotta]
  ---
  # Cannoli

  Crisp shells, sweet ricotta, candied orange.
  """.dedent    # front matter starts at the first column

  let (post, body) = md.splitFrontMatter(Post)
  echo post
  echo body.splitLines[0]
  echo md.fromFrontMatter(Post).title

nbText: """
## Errors point at the file

The front matter is parsed where it is, so the line numbers are those of the Markdown file (the flow sequence runs on until the closing `---`):
"""

nbCode:
  let broken = md.replace("tags: [Sicily, ricotta]", "tags: [Sicily, ricotta")
  try:
    discard broken.fromFrontMatter(Post)
  except YamlError as e:
    echo e.msg

nbText: """
A missing closing line is an error too, pointing at the opening one:
"""

nbCode:
  var issue = YamlIssue()
  discard "---\ntitle: Panna cotta\n\n# Panna cotta".fromFrontMatter(Post, issue)
  echo issue

nbText: """
## No front matter

A file without front matter is not an error: it parses like an empty document, so you get the
type's default value (with `newHook`, if the type has one), and the whole file as the body.
"""

nbCode:
  let plain = "# Biscotti\n\nNo metadata, just almonds.\n"
  let doc = plain.splitFrontMatter(Post)
  echo doc.meta
  echo doc.body == plain

nbText: """
To require front matter, check first with the untyped `splitFrontMatter(s, yaml, body)`, which
only splits (it does not parse) and returns `false` when there is none:
"""

nbCode:
  var yaml, rest = ""
  echo splitFrontMatter(md, yaml, rest), " ", yaml.splitLines.len - 1, " lines of YAML"
  echo splitFrontMatter(plain, yaml, rest)

nbText: """
## Strict, or not

Front matter is often shared by several tools (a site generator reads `layout`, yours reads
`tags`), so the default skips unknown keys. If the files are yours alone, `strict = true` catches
typos:
"""

nbCode:
  var e = YamlIssue()
  discard "---\ntitle: Biscotti\ntgas: [almonds]\n---\n".splitFrontMatter(Post, e, strict = true)
  echo e

nbText: """
## The rules

- The first line of the file is `---` (a UTF-8 byte order mark before it is skipped; a comment after it, `--- # about`, and trailing
  spaces are fine). Anything else first means no front matter.
- It ends at the next line that is `---` or `...`. The body starts on the line after.
- Between them, the [dialect](dialect.html) as usual: one document, typed.
- Never raising: `fromFrontMatter(s, T, err)` and `splitFrontMatter(s, T, err)` (on error, the
  default value and an empty body).

Try it with the *Markdown post* type on the [home page](index.html#try-it).
"""

finishPage
