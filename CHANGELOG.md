# Changelog

What changed in yammy, newest first, one section per release. Every pull request adds a line
under *Unreleased*; a release turns that section into its version and date.
Numbers like (#21) are the pull requests.

## Unreleased

- A changelog: this file, and a page of the docs that shows it.
- Nimony: `OrderedSet` works there too, and untyped values build Nimony's `JsonTree` directly. yammy
  moves its Nimony pin to 57a2d7d3 and uses what Nimony's std added for it (`parseEnum`,
  `parseFloat`, `nimIdentNormalize`, `isNamedTuple`, `OrderedSet`, the JSON builder) (#24).
- Tests: a variant whose branch has a `seq`, the case that crashes on Nimony if yammy didn't clear a new
  branch's fields (#PRNUM).

## 0.1.1 (2026-12-23)

Faster, installable with nimble, and more docs.

- Typed parsing does fewer allocations: 28% fewer instructions, found with callgrind (#21).
- `nimble install yammy` works: yammy is in the Nimble package list (#19).
- Benchmarks compare with openparser 0.4.11 too (#20).
- Docs: a *Compared* page (yammy and the other YAML libraries) and *How docs are made* (#18).
- Docs: every page ends with its own nimib source, folded (#17).
- Docs: the home page says what the dialect is; *Types & hooks* comes before *Front matter* (#15).
- The tiramisù example as Pietro makes it: mascarpone, eggs, sugar, coffee, pavesini (#16).

## 0.1.0 (2026-12-22)

The first release, and the new name: yamly is now **yammy**
([issue #1](https://github.com/pietroppeter/yammy/issues/1)).

- A complete parser and serializer for the dialect: scalars, block and flow style, every
  string style, objects, variants, tuples, sequences, sets, tables, `Option`, `distinct`,
  `ref` and `JsonNode` (#2).
- Compiles on [Nimony](https://pietroppeter.github.io/yammy/nimony.html) from the same code,
  through one small compatibility module (#3); then everything, tests included (#6).
- Strict by design: a key twice in a mapping is an error; strict mode makes unknown keys an
  error too (#4).
- Errors as data: `YamlIssue` with line, column and path, and `validate` to check a document
  without raising (#4).
- Front matter: `let (meta, body) = md.splitFrontMatter(T)` (#4, #10); a comment on the
  opening `---` line doesn't count as content (#13).
- Several documents in one stream (#6).
- Tested against the YAML test suite and 491 real files compared with NimYAML; parsing stays
  linear in time (#6).
- The docs site, with a live checker and a performance page, and the [dialect](DIALECT.md) and
  [decisions](DECISIONS.md) written down (#4, #6); dessert examples and decisions accepted
  (#5, #11).
- Fixes from an adversarial review (#12).
- Docs: links to the site (#7), a review mode on every page, the Norway problem (#8),
  examples anyone can read (#9), the *hell* in the tagline linked (#14).

## Before 0.1.0: yamly

yamly started in January 2023 as a port of [jsony](https://github.com/treeform/jsony) to YAML:
numbers, objects and sequences, both ways. In October 2026 it became a complete parser and
serializer for a written-down dialect (#2), which 0.1.0 released as yammy.
