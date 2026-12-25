## How yammy works: the whole implementation, every line, with what it does and why.
## The code is read from the source when the page is built (lib/source.nim), and the build fails
## if a line of a file is left out.
import nimib
import site, blocks, toc, source

initPage("inside", "How yammy works")

nbText: """
# How yammy <em>works</em>
"""

nbLede: """
All of yammy, every line of it, in the order of the files, with what each part does and why. It
is about 2,000 lines: a hand-written parser that reads YAML straight into your types (no tree in
between), a dumper that writes them back, and a small module for Nimony. The code below is read
from the source when this page is built, so it is always the current one.
"""

nbTldr: """
- No tokenizer and no tree: `parseHook(y, v)` overloads read the text right into `v`, one per
  kind of type, like [jsony](https://github.com/treeform/jsony) does for JSON.
- The parse context is a string and an index, plus the indentation and owner of the current value,
  the flow depth, the path of keys, and the last issue.
- Mappings and sequences are templates that run a body for every entry: each container type
  plugs its own body in.
- Dumping is the mirror: `dumpHook(y, v)` overloads append to a string.
"""

nbTocHere

nbText: """
## The package

`yammy.nim` is two lines: it exports the parser and the dumper.
"""

nbSourceToEnd("src/yammy.nim")

nbText: """
## The parser: parse.nim

### Imports and types

The first lines choose the standard library: Nim's, or Nimony's plus the compatibility module (see
[yammy on Nimony](nimony.html)). Then the three types everything else uses.

`YamlIssue` is an error as data. `YamlParseContext` is the state of a parse:

- `data` and `idx`: the text and where we are in it.
- `ind` and `owner`: the column of whatever introduced the current value (a key or a dash, or
  `-1` at the top) and which of the two it was. A value ends when a line starts at that column
  or less. That is all the indentation logic YAML block style needs.
- `flow`: how many `[` or `{` we are inside. In flow style, indentation doesn't matter and `,`
  ends a value.
- `tok`: where the last scalar or key started, so an error about it points at its first character.
- `path`: the keys and `[i]` that lead here, for error messages like `cakes[0].slices`.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc newYamlParseContext")

nbText: """
### Moving around

Small helpers to look at the text. `col` counts back to the last line break, so the column is
always computed, never tracked. `line` counts line breaks, but it is only used for errors.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc pathString")

nbText: """
### Issues

`issueAt` turns a byte offset into the line and column people read: the column counts UTF-8 code
points, so `è` is one column, not two. The snippet repeats the line with a caret under the column.
`$` makes the one-line message that `YamlError` carries.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc frontMatterStart")

nbText: """
### Finding front matter

Front matter is a first line `---` (after an optional byte order mark) up to a line `---` or
`...`. `splitFrontMatter` only finds the lines; `fromFrontMatter`, further down, parses in place,
so error positions are those of the whole file. These helpers never raise, which matters on
Nimony (next section).
"""

nbSourceUpTo("src/yammy/parse.nim", "proc fieldMatches")

nbText: """
### Matching keys to fields

A key matches a field if it is equal up to Nim's style rules, with `-` read as `_`: `max_size`,
`maxSize` and `max-size` all fill `maxSize`. It compares in place, without making new strings,
because it runs for every field and every key (and it never raises, so it sits before the push).
"""

nbSourceUpTo("src/yammy/parse.nim", "when defined(nimony):")

nbText: """
### Raising

From here on, on Nimony, every proc may raise (`{.push raises.}`). `errorAt` stores the issue in
the context, then raises: on Nim a `YamlError` that carries it, on Nimony a bare `ValueError`
(Nimony's errors are codes, not objects). `error` points at the current position, `errorTok` at
the start of the last token. `attempt` runs a block and another one if the first raised: it is
how yammy asks Nim's own parsers (`parseFloat`, `parseEnum`) and falls back to its message.
"""

nbSourceUpTo("src/yammy/parse.nim", "const")

nbText: """
### Space, comments and markers

`eatSpaceAndComments` skips spaces, line breaks and comments and returns the column of what
follows: it is called before every value. A tab is an error, since YAML doesn't allow tabs for
indentation and quietly accepting them is how files break later. A `#` glued to a value
(`"x"#note`) is an error too: YAML wants a space before a comment.

It returns how much it ate, not the column: finding the column means scanning back to the start of
the line, and doing that for every entry of a long one-line flow collection was quadratic.

`atValueEnd` is the heart of block style: after skipping space, is there a value here, or did the
current one end? It ended at the end of the text, at a document marker, at `,` `]` `}` in flow
style, or on a new line at the owner's column or less. One exception: a block sequence may sit at
the same column as its key.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc atScalarEnd")

nbText: """
### Plain scalars

A plain (unquoted) scalar ends at a line break, at `: ` (a key), at ` #` (a comment), or at a flow
indicator inside flow style. `parseSymbol` reads one line, for numbers, booleans and null.
`parsePlain` reads a string that may go on over more lines: each continuation line must be more
indented than the owner, and line breaks fold (one break is a space, an empty line is a newline).
"""

nbSourceUpTo("src/yammy/parse.nim", "proc foldLineBreak")

nbText: """
### Quoted strings

Double quotes have escapes (all of YAML's, `\x`, `\u` and `\U` included) and fold line breaks
like plain scalars, except that an escaped line break joins lines without a space. Two `\u` can be a surrogate pair, as in JSON. `keep` stops
the folding from trimming spaces that came from an escape. Single quotes have one escape, `''`. An
unterminated string is reported at its opening quote, where the mistake usually is. In block
style, the lines of a quoted string must be indented more than its key or dash, and a `---` or
`...` at the start of one of them is an error, not part of the string: the YAML test suite
caught yammy accepting both.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc parseBlockScalar")

nbText: """
### Block scalars

`|` keeps line breaks, `>` folds them. The header can have a chomping indicator (`-` strips the
final line break, `+` keeps all of them, nothing keeps one) and an indentation digit. Without the
digit, the first non-empty line sets the content indentation. The lines are collected first,
then joined: literal joins with newlines; folded joins with spaces, except around empty and
more-indented lines, as the spec says.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc parseHook*(y: var YamlParseContext, v: var string)")

nbText: """
### Strings and chars

The string hook picks the scalar style from the first character, and refuses what the dialect
leaves out: flow collections where a string is expected, and anchors, aliases, tags and
directives (`&`, `*`, `!`, `%`). If a `:` follows a plain value, it was a mapping: the message says
to quote it if the colon is part of the text. A `char` is a string of length one.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc parseIntLit")

nbText: """
### Numbers

`parseIntLit` reads decimal, `0x`, `0o` and `0b` integers with `_` separators into a sign and an
unsigned magnitude, checking for overflow at each digit. The integer hook then checks the range
of the target type, so `300` into an `int8` is an error, not a wrap around. The negative case is
written so that `low(int64)` fits. (`BiggestUInt` is 32 bits on JavaScript with Nim 1.6, hence
the typed `base`.) Floats take `.inf`, `-.inf` and `.nan` and leave the rest to `parseFloat`.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc parseHook*(y: var YamlParseContext, v: var bool)")

nbText: """
### Booleans and enums

Only `true` and `false` (and their capitalised forms) are booleans: `yes`, `no`, `on` and `off`
are the YAML 1.1 surprises the dialect drops. An enum is its name, style insensitive, or its
ordinal; the error lists the valid names.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc skipNull")

nbText: """
### null, Option and distinct

`skipNull` consumes `null`, `~` or an empty value, unless it is a key (`null: 1` is a mapping).
`Option` and `ref` use it for `none` and `nil`. A distinct type is read as its base type.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc parseKey")

nbText: """
### Keys

`parseKey` reads a plain or quoted key and its `:`. Complex keys (`? `) and keys that would be
collections are refused. `isMappingStart` looks ahead without consuming: it is how a value that
starts with `name: ` is known to be a mapping. A quoted key must fit on one line, and `{{` gets
its own message: it is a template placeholder (found in real Kubernetes and workflow files), not
YAML. `foundText` quotes what was found, for messages
like "Expected a sequence, found 'tiramisù'".
"""

nbSourceUpTo("src/yammy/parse.nim", "proc checkKey")

nbText: """
### Duplicate keys, the path and the owner

`checkKey` makes a second occurrence of a key an error, and says where the first one was. It keeps
the keys in a list while a mapping is small and in a hash table once it has more than 16, so a
mapping of many keys is not quadratic. `inPath` and `withOwner` set state for the duration of a
body and restore it after, so nested values see their own path and owner; `inPath` also stops
collections nested more than `maxDepth` (200) levels, before the stack runs out.
"""

nbSourceUpTo("src/yammy/parse.nim", "template parseFlowSeqImpl")

nbText: """
### Flow collections

`[a, b]` and `{a: 1, b: 2}`: a loop that runs the body for each entry and expects `,` or the
closing bracket after it. Being templates, they have no idea what the entries become: the body
decides. `key` is injected into the body of the mapping templates. `flowSpace` keeps the lines of
a flow collection indented more than its owner; an empty entry (`[a, , b]`) is an error; `a: 1`
inside `[...]` must be written `{a: 1}`; and `notAKey` refuses a flow collection used as a key.
"""

nbSourceUpTo("src/yammy/parse.nim", "template parseSeqImpl")

nbText: """
### Block sequences

`parseSeqImpl` takes flow or block style. In block style, every `- ` must be at the same column
`c`: the entry's value is parsed with owner `c`, so it ends when a line comes back to that
column. A dash further right is a bad indentation, not a nested sequence by accident.
"""

nbSourceUpTo("src/yammy/parse.nim", "template parseMapImpl")

nbText: """
### Block mappings

The same, for keys: every key at column `c`, each value parsed with owner `c`. A null or empty
value is an empty collection, so `tags:` with nothing after it is an empty `seq`.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc editDistance")

nbText: """
### Did you mean

In strict mode, an unknown key looks for the closest field: a prefix match or a small edit
distance gives "Did you mean", otherwise the error lists the fields.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc parseHook*[T](y: var YamlParseContext, v: var seq[T])")

nbText: """
### Declarations, and skipping a value

The container hooks call each other (an object of seqs of objects), so they are declared before
they are defined. `skipValue` reads a value nobody wants (an unknown key's) and still checks that
it is valid: on Nim by reading it as a `JsonNode`, on Nimony by walking it.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc parseHook*[T](y: var YamlParseContext, v: var seq[T]) =")

nbText: """
### seq, array and set

Each is a body for `parseSeqImpl`. An array keeps the default value of entries the YAML leaves out
and refuses too many. The index arithmetic is for arrays that don't start at 0.
"""

nbSourceUpTo("src/yammy/parse.nim", "template parseSetImpl")

nbText: """
### Hash sets and tables

A table's keys are parsed as strings first, then, for other key types, read by their own
hook in a small context of their own (`parseKeyAs`). That context is `raw`: the key's text is the
value, not YAML to parse a second time, or the key `"a #b"` would become `a`. A key twice is an error here too, even
when two spellings give the same key (`1` and `0x1` in a `Table[int, ...]`).
"""

nbSourceUpTo("src/yammy/parse.nim", "template isField")

nbText: """
### Fields and hooks

`parseFields` handles one key of an object or named tuple: `renameHook` may change the key first,
then the field that matches is parsed, once (a second key for the same field is an error, even
spelled differently). An unknown key is skipped, or in strict mode it is an error listing the
fields.

`FieldsDone` remembers both kinds. When the discriminator of an object variant comes, `checkBranch`
looks back: a key before it that belongs to a branch would lose its value, so it is an error. On
Nimony it also prevents reading the bytes of one branch as another's type. The macros find the
discriminator and the branches' fields in the type (Nim only).
"""

nbSourceUpTo("src/yammy/parse.nim", "proc parseHook*[T: tuple]")

nbText: """
### Tuples

A named tuple is a mapping, an unnamed one a sequence, read in order.
"""

nbSourceUpTo("src/yammy/parse.nim", "when not defined(nimony):")

nbText: """
### Objects and object variants

`newHook` sets defaults before the first key, `postHook` runs after the last one. An object
variant on Nim needs the macros above: when the discriminator's key comes, `newVariant` makes a new object of that branch (Nim doesn't let you change a
discriminator in place), copying the fields read so far. On Nimony a plain assignment does it.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc parseHook*[T](y: var YamlParseContext, v: var ref T) =")

nbText: """
### ref
"""

nbSourceUpTo("src/yammy/parse.nim", "type PlainKind*")

nbText: """
### Values without a type

For `JsonNode` there is no type to decide, so the YAML 1.2 core schema does: `plainKind` says
whether a plain scalar is null, a boolean, an integer, a float or a string, and a quoted scalar is
always a string. Then the shape of the YAML gives arrays and objects. Nimony's JSON is built
differently, so yammy writes JSON text for its parser.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc fromYaml*[T](y: var YamlParseContext")

nbText: """
### One document

`checkChars` runs once a document is read: invalid UTF-8 and control characters are errors.

`fromYaml` skips an optional `---`, parses the value, and then wants the end of the text (an
optional `...` aside, with nothing but a comment after it on its line). Anything else is an error, and a second `---` points to `fromYamlDocs`.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc fromFrontMatter*[T](y: var")

nbText: """
### Front matter

No front matter parses like an empty document (so missing keys keep their defaults) and leaves
the whole text as body. A front matter that is never closed is reported at its opening line.
"""

nbSourceUpTo("src/yammy/parse.nim", "proc nextDoc")

nbText: """
### Several documents

`nextDoc` parses the next document of a stream into `v`, skipping empty ones and stray `...`
markers, with the context reset for each document but the position kept, so errors give lines of
the whole stream. `yamlDocs` and `fromYamlDocs` loop over it.
"""

nbSourceUpTo("src/yammy/parse.nim", "when defined(release):")

nbText: """
### Errors as data

The pushed pragmas end here. `catching` turns an error into a `YamlIssue` (a hook's own exception
too, on Nim), and every `err` overload and `validate` use it: they never raise, on Nim, Nimony or
JavaScript, which is what an editor or a web page wants.
"""

nbSourceToEnd("src/yammy/parse.nim")

nbText: """
## The dumper: dump.nim

### The context

Dumping appends to a string. `ind` is the indentation of the current level; `sep` puts the space
between a key or dash and a scalar.
"""

nbSourceUpTo("src/yammy/dump.nim", "when defined(release):")

nbText: """
### When a string needs quotes

`needsQuotes` is careful in the other direction from the parser: a string is quoted if *any* YAML
parser, 1.1 or 1.2, could read it as something else. So `no`, `on`, `1.10`, `22:22` and `+.5`
come out quoted, and a file yammy writes means the same thing everywhere.
"""

nbSourceUpTo("src/yammy/dump.nim", "proc canDumpLiteral")

nbText: """
### Multi-line strings

A multi-line string becomes a literal block (`|`, or `|-` without a final line break) when that
gives the same string back; otherwise it is double quoted with `\n`.
"""

nbSourceUpTo("src/yammy/dump.nim", "proc dumpHook*(y: var YamlDumpContext, v: string)")

nbText: """
### Scalars

Floats write `.inf`, `-.inf` and `.nan` the YAML way, `none` and `nil` are `null`.
"""

nbSourceUpTo("src/yammy/dump.nim", "proc dumpHook*[T](y: var YamlDumpContext, a: openArray[T])")

nbText: """
### Sequences and mappings

The mirror of the parser's templates: the body dumps each entry. A nested collection starts on a
new line, indented by two.
"""

nbSourceUpTo("src/yammy/dump.nim", "proc quoted*")

nbText: """
### Keys
"""

nbSourceUpTo("src/yammy/dump.nim", "proc dumpHook*[T](y: var YamlDumpContext, a: openArray[T]) =")

nbText: """
### Collections and tables
"""

nbSourceUpTo("src/yammy/dump.nim", "proc fieldCount")

nbText: """
### Objects and tuples

Fields for which `skipHook(T, name)` is true are left out. An unnamed tuple's entries have
different types, so its sequence is written out instead of using `dumpSeqImpl`.
"""

nbSourceUpTo("src/yammy/dump.nim", "proc dumpHook*[T](y: var YamlDumpContext, v: ref T) =")

nbText: """
### ref, JSON, and the entry point
"""

nbSourceToEnd("src/yammy/dump.nim")

nbText: """
## On Nimony: nimony.nim

Imported only by Nimony; [yammy on Nimony](nimony.html) explains each point of its comment.
"""

nbSourceToEnd("src/yammy/nimony.nim")

checkWalked()
finishPage
