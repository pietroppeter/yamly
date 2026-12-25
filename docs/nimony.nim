## yammy on Nimony: how one codebase compiles with both Nim and Nimony.
import nimib, tabelline, tabelline/nimib
import site, blocks, toc, source

initPage("nimony", "yammy on Nimony")

nbText: """
# yammy on <em>Nimony</em>
"""

nbLede: """
[Nimony](https://github.com/nim-lang/nimony) is the new compiler that becomes Nim 3. yammy
compiles with it from the same code as with Nim: one switch, one compatibility module (now
empty: Nimony's standard library caught up), and a few habits that make generic code work on both. This page shows each of them, with the code
taken from yammy's source when the page is built.
"""

nbTldr: """
- One codebase: `when defined(nimony)` in a few places, and `yammy/nimony.nim`, which listed
  what Nimony's standard library didn't have. Nimony added all of it in December 2026, so the
  module has no code left.
- Every type and hook works on both, object variants and `OrderedSet` included.
- Errors: on Nimony an exception is an error code, so the issue stays in the parse context;
  `validate` and the `err` overloads give the same `YamlIssue` on both compilers.
- `tests/tboth.nim` runs on Nim, on Nim's JavaScript backend and on a pinned Nimony in CI, with
  the same output.
"""

nbTocHere

nbText: """
## One switch

Both `parse.nim` and `dump.nim` start like this. Nim gets its standard library; Nimony gets its
own, plus the compatibility module, plus the `v2` feature, which turns on what Nimony keeps from
Nim 2 (untyped generics and templates among them).
"""

nbSourceDecl("src/yammy/parse.nim", "when defined(nimony):", "import nimony")

nbText: """
Everything else is the same text for both compilers. Where they differ, a `when defined(nimony)`
says so, next to the reason, and there are not many of them: the next sections are the whole list.

## The compatibility module

`yammy/nimony.nim` is imported only by Nimony. Its doc comment is the summary of this page. Until
yammy 0.1.1 its code was three procs that Nim's `strutils` had and Nimony's didn't:
`nimIdentNormalize`, `parseEnum` and `parseFloat`. Nimony has them now, so the module is only its
comment and an `export` of `std/strutils`:
"""

nbSourceDecl("src/yammy/nimony.nim", "import std/strutils")

nbNote(nkIdea, """
Pietro's view, from the start of this work: this layer belongs in Nimony itself, not in every
library. That is what happened: Araq gave the list of gaps below to his agent, and Nimony
[f7b8402b](https://github.com/nim-lang/nimony/commit/f7b8402b) (2026-12-22) filled them.
""")

nbText: """
## Errors without exception objects

On Nim, a parse error is a `YamlError`, an exception object that carries the `YamlIssue` (message,
line, column, path, snippet). Nimony has no exception objects: what is raised is an `ErrorCode`, a
plain value. So yammy stores the issue in the parse context first, then raises:
"""

nbSourceDecl("src/yammy/parse.nim", "when defined(nimony):", "template errorAt")

nbText: """
Whoever catches the error reads `y.issue`. That is what `catching` does, for every overload that
returns the issue instead of raising (`fromYaml(s, T, err)`, `validate`, and the others):
"""

nbSourceDecl("src/yammy/parse.nim", "template catching")

nbText: """
Nimony also wants every routine that can raise to say so with `{.raises.}`, and a routine that
calls one outside `try` must say so too. yammy pushes the pragma on every proc of the parser,
but only after the helpers that never raise (the context, positions, issues, front matter
splitting), so the never-raising overloads can call them freely:
"""

nbSourceDecl("src/yammy/parse.nim", "when defined(nimony):", "push raises")

nbText: """
The push ends just before `catching`, so the `err` overloads and `validate` are plain procs on
Nimony too. A small `attempt` template hides the other difference, how to catch "any error":
"""

nbSourceDecl("src/yammy/parse.nim", "when defined(nimony):", "template attempt")

nbText: """
## Generic code, checked early

Nim checks a generic proc's body when it is instantiated. Nimony checks it before, against the
constraints of its type parameters. Three habits follow from that.

**One overload per kind of type.** `when T is object: ... fieldPairs ...` is not enough on Nimony:
the body must make sense for a `T` that is only known to be an object. So each kind gets its own
overload, constrained to what its body needs, and type classes like `Table[K, V] | OrderedTable[K, V]`
are not used as parameter types. The bodies they would share are templates:
"""

nbSourceDecl("src/yammy/parse.nim", "template parseTableImpl")
nbSourceDecl("src/yammy/parse.nim", "proc parseHook*[K, V](y: var YamlParseContext, v: var Table[K, V]) =")
nbSourceDecl("src/yammy/parse.nim", "proc parseHook*[K, V](y: var YamlParseContext, v: var OrderedTable[K, V]) =")

nbText: """
**Constraints the std asks for.** Nimony's `HashSet[T]` and `OrderedSet[T]` only exist for a
`T: Keyable` (a concept: hashable and comparable), so the overloads say it too. Nim has no
`Keyable`, hence the `when`:
"""

nbSourceDecl("src/yammy/parse.nim", "when defined(nimony):", "y.parseSetImpl")

nbText: """
**`fieldPairs` in procs, not in templates.** `fieldPairs` unrolls a loop over the fields of an
object. Inside a template, Nimony renames the loop variables for hygiene before unrolling, and the
unrolled body can't find them. So the loop that parses fields is a generic proc, `parseFields`.
The field name is not a compile-time constant there either, which is why the discriminator check
(Nim only, see below) is behind a template that is simply `true` on Nimony:
"""

nbSourceDecl("src/yammy/parse.nim", "template isField")
nbSourceDecl("src/yammy/parse.nim", "proc parseFields[T]")

nbText: """
## Tuples

A named tuple is a mapping in YAML and an unnamed one is a sequence. `typetraits` tells them
apart with `isNamedTuple`, on both compilers now (until yammy 0.1.1, Nimony's didn't have it, and
yammy looked for a first field called `Field0`). It works in a `when` inside a generic, so each
tuple compiles only its own branch:
"""

nbSourceDecl("src/yammy/parse.nim", "proc parseHook*[T: tuple]")

nbText: """
## Object variants, without macros

On Nim, yammy reads an object variant with a few small macros: one finds the discriminator's name
in the type (`getTypeImpl`), one makes a new object of the right branch (`T(kind: value)`), one
reads the field. Nimony's macros can't read a type yet, so none of this compiles there.

It turns out Nimony doesn't need it. It lets you assign the discriminator of an object variant
like any other field, and then `fieldPairs` walks the fields of the new branch. So the plain field
loop already works: the key `shape` sets the discriminator, and the keys after it find the fields
of that branch. One catch: the bytes of the old branch stay where they are, so `parseFields` clears
the new fields before anything can read an int as a string. (Rechecked on Nimony 57a2d7d3,
2026-12-25: setting `diameter`, then `shape = square`, then reading `label` still crashes, so the
clearing stays.)
"""

nbSourceDecl("src/yammy/parse.nim", "proc parseHook*[T: object](y: var YamlParseContext, v: var T) =")

nbText: """
The rule is the same on both compilers: the discriminator comes before the fields of its branch, and
a key that comes too early is an error.
A field of another branch is an unknown key (an error in strict mode, which lists the fields of
the branch that was chosen). For comparison, the Nim side:
"""

nbSourceDecl("src/yammy/parse.nim", "when not defined(nimony):", "macro discriminatorName")

nbNote(nkCareful, """
On Nim, `newHook` runs again after the discriminator makes a new object, so a hook can set
defaults for the branch's fields. On Nimony the object is not remade, so it runs once, before
the first key.
""")

nbText: """
## `distinct`

A distinct type is read as its base type. `var x: distinctBase(T)` doesn't compile in a Nimony
generic, but `default(distinctBase(T))` does, on both:
"""

nbSourceDecl("src/yammy/parse.nim", "proc parseHook*[T: distinct]")

nbText: """
## JSON: two different libraries

For values without a type (`JsonNode` on Nim), the two standard libraries are really different.
Nim's `std/json` is a tree of `ref` nodes you build with `newJObject`, `add` and `[]=`. Nimony's is
a single flat buffer of NIF tokens, a `JsonTree`, read through `JsonNode` cursors; there are no
constructors for single nodes. Instead it has a builder that appends values in order:
`buildArray`, `buildObject`, `buildMember`, `addValue` and `addNull`.

So on Nimony yammy appends each YAML value to the tree as it reads it (until yammy 0.1.1, with no
builder yet, it wrote JSON text and handed it to `parseJson`). The scalars are
resolved by the same `plainKind` on both compilers (YAML 1.2 core schema: `yes` stays a string,
`1.10` is a float), so both give the same JSON:
"""

nbSourceDecl("src/yammy/parse.nim", "proc plainKind*")
nbSourceDecl("src/yammy/parse.nim", "when defined(nimony):", "proc addJson")

nbText: """
To write a `JsonTree` back as YAML, dump its root: `tree.root.toYaml` (a `JsonTree` can't be
copied, so `toYaml` takes the cursor).

## What is missing in Nimony

Less than before. On 2026-12-22 this section listed six gaps, and Araq gave it to his agent: the
same day, Nimony [f7b8402b](https://github.com/nim-lang/nimony/commit/f7b8402b) ("stdlib:
parseEnum, parseFloat, nimIdentNormalize, isNamedTuple, OrderedSet, JSON builder") filled four
of them. yammy moved its Nimony pin past it on 2026-12-25 and dropped each workaround:
"""

proc gapsTable(): Tabella =
  type Row = tuple[what, before, now: string]
  let rows: seq[Row] = @[
    ("exception objects", "the issue is kept in the context, then `raise ValueError`",
      "still missing (\"a language question\"): same workaround"),
    ("`nimIdentNormalize`, `parseEnum`, `parseFloat`", "in `yammy/nimony.nim`",
      "in `std/strutils`: yammy's copies deleted"),
    ("`isNamedTuple`", "unnamed fields are called `Field0`…",
      "in `std/typetraits`: `when T.isNamedTuple` on both"),
    ("macros that read types", "not needed: assign the discriminator", "nothing, for yammy"),
    ("`JsonNode` constructors", "JSON text, then `parseJson`",
      "a builder in `std/json`: yammy builds the `JsonTree` directly"),
    ("`OrderedSet`", "none: Nim only", "in `std/sets`: works on both"),
    ("assigning a discriminator resets the branch", "yammy clears the new fields",
      "still missing at 57a2d7d3: same workaround")]
  tabella(rows):
    optCssTheme()
    optRowStriping()
    colsLabel {"what": "Missing", "before": "yammy until 0.1.1", "now": "now (Nimony 57a2d7d3)"}
    fmtMarkdown cols("what", "before", "now")

nbTable gapsTable()

nbText: """
## Tested on both

`tests/tboth.nim` is the part of the test suite that runs everywhere. It uses plain asserts
(Nimony has no `unittest` yet) and prints one line per group, then `ok`. This is its group for
tables, sets, tuples, `distinct`, hooks, variants and JSON:
"""

nbSourceDecl("tests/tboth.nim", "block:", "echo \"types\"")

nbText: """
The same lines run on Nim (C and JavaScript) and on Nimony:

```text
nim r tests/tboth.nim                        # Nim, C
nim js -d:nodejs -r tests/tboth.nim          # Nim, JavaScript
nimony c -r -p:src tests/tboth.nim           # Nimony
```

CI runs the last one on a Nimony pinned to one commit, built from source (about three minutes),
so a change in Nimony shows up as a pull request that moves the pin, not as a red build out of the
blue.
"""

finishPage
