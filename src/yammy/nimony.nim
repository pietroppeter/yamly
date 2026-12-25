## The Nimony compatibility layer of yammy: what yammy needs that Nimony's standard library
## doesn't have yet, or has differently. Imported by parse.nim and dump.nim only under
## `when defined(nimony)`; the rest of yammy is the same code for both compilers.
##
## Since Nimony f7b8402b (2026-12-22), Nimony's std has what this module used to add:
## `nimIdentNormalize`, `parseEnum` and `parseFloat` (std/strutils), `isNamedTuple`
## (std/typetraits), `OrderedSet` (std/sets) and a builder for `JsonTree` (std/json). So this
## module has no code of its own any more: it is the list of what is still different.
##
## What is different in Nimony, and how yammy deals with it:
## - Exceptions are `ErrorCode` values, no exception objects: yammy keeps the issue in its
##   context (`YamlParseContext.issue`) and raises `ValueError` (see `errorAt` in parse.nim).
##   `fromYaml(s, T, err)` and `validate` return the issue on both compilers.
## - Every proc that can raise says so (`{.raises.}`): parse.nim pushes it on all its procs
##   after the helpers that never raise.
## - Generic bodies are checked before instantiation: each kind of type gets its own overload
##   (`[T: object]`, `[T: tuple]`, `Table[K, V]`, `OrderedTable[K, V]`), no type classes like
##   `Table | OrderedTable` as parameter types, and `fieldPairs` loops live in procs, not in
##   templates. The element type of a HashSet or an OrderedSet must be `Keyable`.
## - Macros can't read a type yet (no `getTypeImpl`), but Nimony lets you assign an object
##   variant's discriminator, and then `fieldPairs` walks the new branch: so variants work
##   with plain `fieldPairs`, and no macro is needed. The new branch keeps the old branch's
##   bytes (still so at Nimony 57a2d7d3), so parse.nim clears its fields.
## - `std/json` is a NIF token tree (`JsonTree`, read through `JsonNode` cursors): yammy
##   builds it with `buildArray`, `buildObject` and `addValue`. Dump with `tree.root.toYaml`.
import std/strutils
export strutils
