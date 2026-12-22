## The Nimony compatibility layer of yammy: what yammy needs that Nimony's standard library
## doesn't have yet, or has differently. Imported by parse.nim and dump.nim only under
## `when defined(nimony)`; the rest of yammy is the same code for both compilers.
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
##   templates. A HashSet's element type must be `Keyable`.
## - `isNamedTuple` is not in Nimony's typetraits yet: unnamed tuple fields are `Field0`,
##   `Field1`..., so that is how yammy tells them apart.
## - Macros can't read a type yet (no `getTypeImpl`), but Nimony lets you assign an object
##   variant's discriminator, and then `fieldPairs` walks the new branch: so variants work
##   with plain `fieldPairs`, and no macro is needed.
## - `std/json` is a NIF token tree made by its parser (`JsonTree`, read through `JsonNode`
##   cursors): yammy writes JSON text and lets `parseJson` build it. Dump with
##   `tree.root.toYaml`.
## - Not in Nimony yet, so Nim only: `OrderedSet` (Nimony's std/sets has HashSet only).
## - Missing from Nimony's strutils: `nimIdentNormalize`, `parseEnum`, `parseFloat`: below.
import std/[strutils, parseutils]
export strutils

func nimIdentNormalize*(s: string): string =
  ## like Nim 2's strutils.nimIdentNormalize: first char kept, then lowercase, no `_`
  if s.len == 0: return ""
  result = newStringOfCap(s.len)
  result.add s[0]
  for i in 1 ..< s.len:
    let c = s[i]
    if c == '_': continue
    result.add toLowerAscii(c)

proc parseEnum*[T: enum](s: string): T {.raises.} =
  ## like Nim 2's strutils.parseEnum: the name, style insensitive (first char exact)
  let n = nimIdentNormalize(s)
  for i in ord(low(T)) .. ord(high(T)):
    let e = T(i)
    if nimIdentNormalize($e) == n:
      return e
  raise ValueError

proc parseFloat*(s: string): float {.raises.} =
  ## like Nim 2's strutils.parseFloat
  var f = 0.0
  if s.len == 0 or parseutils.parseFloat(s, f) != s.len:
    raise ValueError
  f
