# The yammy dialect

*sweet typed yaml dialect without [hell](https://ruudvanasseldonk.com/2023/01/11/the-yaml-document-from-hell)*, version 0.1

yammy reads a small part of YAML, the part people write by hand in config files and front matter.
It reads it **into a Nim type**. The type says what each value is, so `no` is a string when the
field is a string, and an error when the field is a bool. Nothing is guessed.

Every yammy document is meant to be valid YAML 1.2. The reverse is not true: whatever is left out
below is an error, with a line, a column and a message saying it is not supported.

## Documents

- `fromYaml` reads one document. An optional `---` may start it and an optional `...` may end
  it; a second document is an error that points to `fromYamlDocs`.
- **Several documents** (a stream): `fromYamlDocs` and the iterator `yamlDocs` read documents
  separated by `---` lines, each into the same type. `...` may end a document; after it the next
  one may start without `---`. Empty documents are skipped. Lines and columns are the stream's.
- An empty document, or `null`, gives the default value of the type.
- **Front matter**: a Markdown (or any text) file can start with a yaml document between a first
  line `---` and the next line `---` (or `...`). `fromFrontMatter` reads only that part, and
  reports lines and columns of the whole file. A UTF-8 BOM before the first `---` is skipped,
  and either `---` line can have a comment (`--- # about this page`).

## Whitespace and comments

- Indentation is spaces only. A tab is never whitespace: before a key, a value or a comment it is
  an error. Inside a text (`a<tab>b`) it is part of it.
- The text is UTF-8. A byte order mark at the start is skipped; control characters are errors
  (write them as escapes, `"\x01"`).
- `#` starts a comment, at the start of a line or after a space.
- Line endings can be `\n` or `\r\n`.

## Mappings

- Block style, one `key: value` per line, nested by indentation:
  ```yaml
  bakery:
    name: Corner Bakery
    city: Milan
  ```
- Flow style: `{name: Corner Bakery, city: Milan}`. Flow collections can span lines and nest,
  but cannot contain block collections.
- Keys are plain or quoted strings on one line, with their `:` on the same line. Complex keys
  (`? key`), collections as keys and empty keys (`: 1`) are not supported; `"": 1` is fine.
- Inside a flow sequence a mapping needs its braces: `[{tiramisù: 6}]`, not `[tiramisù: 6]`.
- The lines of a flow collection or of a quoted string are indented more than their key or dash.
- **A key can appear only once** in a mapping. A second one is always an error, also when it
  differs only by style (`user_name` and `user-name` both set the field `userName`).
- Into an object: a key matches a field when it is equal to its name, or equal up to style
  (`user_name`, `user-name` and `userName` all match `userName`).
  - A missing key keeps the field's default value.
  - An unknown key is skipped. In **strict mode** it is an error, and the message suggests
    the closest field (`Unknown key 'nmae'. Did you mean 'name'?`).
- Into a `Table`: keys are parsed with the table's key type, so `Table[int, string]` needs
  integer keys.

## Sequences

- Block style, one `- value` per line. The dashes may sit at the same indentation as the parent
  key:
  ```yaml
  dolci:
  - tiramisù
  - cannoli
  ```
- Flow style: `[tiramisù, cannoli]`.
- Sequences fill `seq`, `array` (entries left out keep their default, too many is an error),
  `set`, `HashSet`, `OrderedSet` and unnamed tuples.

## Scalars

The type decides how a scalar is read.

- `string`: plain (also on several lines, folded into one), `'single quoted'` (`''` is a quote), `"double quoted"` (with `\n`, `\t`, `\uXXXX` and the other YAML escapes; a JSON surrogate pair is one character), literal `|` and folded `>` block scalars with chomping (`-`, `+`) and indentation indicators. An empty value is `""`.
- `char`: a string of exactly one ASCII character (Nim's `char` is one byte)
- `bool`: `true`, `True`, `TRUE`, `false`, `False`, `FALSE`. Not `yes`, `no`, `on`, `off`, `y`, `n`.
- integers: decimal, `0x` hex, `0o` octal, `0b` binary, with an optional sign and `_` between digits. Out of range for the type (also a `range`) is an error. Not `0755` as octal: that is 755.
- floats: decimal and exponent notation, `_` between digits, `.inf`, `-.inf`, `.nan` (also capitalized). Too big for the type is an error.
- `enum`: the name of a value, style insensitive, or its ordinal
- `Option[T]`, `ref T`: `null`, `Null`, `NULL`, `~` or an empty value give `none` or `nil`
- `distinct`: as its base type
- object variants: the discriminator key must come before the keys of its branches: a key before it that
  would lose its value is an error. One `case` per object.
- `JsonNode`: any value; plain scalars resolved with the YAML 1.2 core schema (`no` is a string, `0x10` an int, `0b10` a string)

So, from [the yaml document from hell](https://ruudvanasseldonk.com/2023/01/11/the-yaml-document-from-hell):
`NO` (Norway), `1.10`, `22:22` and `010` are what they look like when the field is a string.

## Left out on purpose

These are errors, each with its own message:

- anchors (`&a`), aliases (`*a`) and merge keys (`<<: *a`, `<<: {a: 1}`)
- tags (`!!str`, `!custom`) and directives (`%YAML`)
- complex mapping keys (`? key`), YAML sets written with `?`, collections as keys, empty keys
- keys and their `:` on different lines, and mappings without braces inside flow sequences
- several documents where one is expected (`fromYaml`); `fromYamlDocs` reads them
- tabs as whitespace

How this holds up on real YAML: run on the 402 cases of the official
[YAML test suite](https://github.com/yaml/yaml-test-suite), yammy reads 167 of the valid ones to
the suite's own JSON, refuses the other 141 with one of the rules above, and refuses all 94
invalid ones. It never gives a different value and never accepts invalid YAML
(`tests/corpus/yts.nim`, run in CI). CI also compares 100,000 random documents with npm's
[yaml](https://github.com/eemeli/yaml): what yammy reads, it reads to the same value
(`tests/corpus/random.nim`).

A config file is easier to read without them, and anchors are where
[billion laughs](https://en.wikipedia.org/wiki/Billion_laughs_attack) documents come from.

Collections nest at most 200 levels deep.

## Errors

An error points at the token that caused it, with a 1-based line and column (in characters),
the path of the value and the line itself:

```text
line 7, column 15, at cakes[0].slices: Invalid integer: eight
 7 |       slices: eight
   |               ^
```

`validate`, and the overloads of `fromYaml` and `fromFrontMatter` that take `err`, give the same
error as data (`YamlIssue`: `msg`, `line`, `column`, `offset`, `path`, `snippet`) and never raise.

## Dumping

`toYaml` writes block style, two spaces per level, and reads back to the same value (one exception:
`some(none)` in an `Option[Option[T]]` is `null`, like `none`). Strings must be UTF-8. It quotes
every string that another YAML parser (1.1 or 1.2) could read as something else (`"no"`,
`"1.10"`, `"y"`, `"~"`, `"0x10"`), and writes strings with line breaks as literal block scalars. Quoting only those, rather than every
string, keeps the output looking hand-written; the check errs on the safe side (anything starting
with a digit is quoted). The rule in full, and why:
[Types & hooks, When a string is quoted](https://pietroppeter.github.io/yammy/types.html#when-a-string-is-quoted).
