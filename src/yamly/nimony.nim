## The Nimony compatibility layer of yamly: what yamly needs that Nimony's standard library
## doesn't have yet, or has differently. Imported by parse.nim and dump.nim only under
## `when defined(nimony)`; the rest of yamly is the same code for both compilers.
##
## What is different in Nimony, and how yamly deals with it:
## - Exceptions are `ErrorCode` values, no exception objects: yamly keeps the message in its
##   context (`YamlParseContext.err`) and raises `ValueError` (see `error` in parse.nim).
##   `fromYaml(s, T, err)` returns the message on both compilers.
## - Every proc that can raise says so (`{.raises.}`): parse.nim pushes it on all its procs.
## - Generic bodies are checked before instantiation, so `when T is object` doesn't make
##   `fieldPairs` available: that needs an overload constrained to `object` (yamly has it).
## - Not yet in Nimony's std, so not in yamly-on-Nimony (yet): JsonNode values (Nimony's
##   `std/json` is a read-only NIF view), macros that read types (`getTypeInst`, used for
##   object variants), `isNamedTuple`/`tupleLen` (tuples), `HashSet`/`Table` overloads.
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
