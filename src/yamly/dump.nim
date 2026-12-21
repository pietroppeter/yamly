when defined(nimony):
  # Nimony: the compatibility layer (see nimony.nim)
  import std / [options, assertions]
  import nimony
  {.feature: "v2".}   # Nim 2 compatibility: untyped generics and templates, and more
else:
  import std / [strutils, options, typetraits, tables, sets, json]

type
  YamlDumpContext* = object
    data*: string
    ind*: int

template add*(y: var YamlDumpContext, s: string | char) = y.data.add s

template newLineAndIndent*(y: var YamlDumpContext) = y.add '\n' & ' '.repeat(y.ind)

template indent*(y: var YamlDumpContext, body: untyped) =
  inc y.ind, 2
  body
  dec y.ind, 2

template lastChar*(y: YamlDumpContext): char =
  assert y.data.len > 0
  y.data[y.data.high]

template sep*(y: var YamlDumpContext) =
  ## separates a scalar value from its key or dash
  if y.ind > 0:
    y.add ' '

when defined(release):
  {.push checks: off, inline.}

const
  reservedWords = ["true", "false", "yes", "no", "on", "off", "y", "n",
    "null", "~", ".inf", "+.inf", "-.inf", ".nan", "<<", "=", "-", "?", ":"]
  indicators = {'-', '?', ':', ',', '[', ']', '{', '}', '#', '&', '*', '!',
    '|', '>', '\'', '"', '%', '@', '`'}

proc needsQuotes*(s: string): bool =
  ## true if string cannot be dumped as a plain scalar,
  ## either because it would not be valid yaml or because a yaml parser
  ## (1.1 or 1.2) could read it as something which is not a string
  if s.len == 0 or s[0] in indicators or s[0] in {' ', '\t'} or s[s.len - 1] in {' ', '\t', ':'}:
    return true
  if s.toLowerAscii in reservedWords:
    return true
  # anything which looks like a number (also sexagesimal 1:20 or version 1.10)
  if s[0] in Digits or s[0] in {'+', '.'} and s.len > 1 and s[1] in Digits or
      s.len > 1 and s[0] == '+' and s[1] == '.':
    return true
  for i, c in s:
    if c < ' ' or c == '\x7F':
      return true
    if c == ':' and i + 1 < s.len and s[i + 1] == ' ':
      return true
    if c == '#' and i > 0 and s[i - 1] == ' ':
      return true
  false

proc dumpDoubleQuoted*(y: var YamlDumpContext, s: string) =
  ## dumps a double quoted string escaping as needed
  y.add '"'
  for c in s:
    case c
    of '"': y.add "\\\""
    of '\\': y.add "\\\\"
    of '\n': y.add "\\n"
    of '\t': y.add "\\t"
    of '\r': y.add "\\r"
    of '\0': y.add "\\0"
    of '\x01'..'\x08', '\x0B', '\x0C', '\x0E'..'\x1F', '\x7F':
      y.add "\\x" & toHex(ord(c), 2)
    else: y.add c
  y.add '"'

proc canDumpLiteral(s: string): bool =
  ## true if a multi line string can be dumped as a literal block scalar
  if '\n' notin s or s.strip(chars = {'\n'}).len == 0 or s.endsWith("\n\n") or
      s[0] in {' ', '\t'}:
    return false
  for line in s.split('\n'):
    if line.len > 0 and line.strip(chars = {' '}).len == 0:
      return false
    for c in line:
      if c < ' ' and c != '\t' or c == '\x7F':
        return false
  true

proc dumpLiteral(y: var YamlDumpContext, s: string) =
  ## dumps a multi line string as a literal block scalar (`|`)
  let content = if s.endsWith('\n'): s[0 ..< s.len - 1] else: s
  y.add(if s.endsWith('\n'): "|" else: "|-")
  let ind = if y.ind > 0: y.ind else: 2
  for line in content.split('\n'):
    y.add '\n'
    if line.len > 0:
      y.add ' '.repeat(ind)
      y.add line

proc dumpHook*(y: var YamlDumpContext, v: string) =
  ## dumps a string as plain, double quoted or literal block scalar
  y.sep
  if canDumpLiteral(v):
    y.dumpLiteral(v)
  elif needsQuotes(v):
    y.dumpDoubleQuoted(v)
  else:
    y.add v

proc dumpHook*(y: var YamlDumpContext, v: char) =
  y.dumpHook($v)

proc dumpHook*(y: var YamlDumpContext, v: bool) =
  y.sep
  y.add(if v: "true" else: "false")

proc dumpHook*[T: SomeInteger](y: var YamlDumpContext, v: T) =
  y.sep
  y.add $v

proc dumpHook*[T: SomeFloat](y: var YamlDumpContext, v: T) =
  y.sep
  if v != v: y.add ".nan"
  elif v == Inf: y.add ".inf"
  elif v == NegInf: y.add "-.inf"
  else: y.add $v

proc dumpHook*[T: enum](y: var YamlDumpContext, v: T) =
  y.dumpHook($v)

proc dumpHook*[T](y: var YamlDumpContext, v: Option[T]) =
  if v.isSome:
    y.dumpHook(v.get)
  else:
    y.sep
    y.add "null"

when not defined(nimony):
  # not in Nimony yet: distinctBase in a generic (see nimony.nim)
  proc dumpHook*[T: distinct](y: var YamlDumpContext, v: T) =
    y.dumpHook(distinctBase(T)(v))

proc dumpHook*[T](y: var YamlDumpContext, a: openArray[T])
proc dumpHook*[T](y: var YamlDumpContext, v: set[T])
proc dumpHook*[T: object](y: var YamlDumpContext, v: T)
proc dumpHook*[T](y: var YamlDumpContext, v: ref T)
when not defined(nimony):
  proc dumpHook*[T](y: var YamlDumpContext, v: HashSet[T] | OrderedSet[T])
  proc dumpHook*[K, V](y: var YamlDumpContext, v: Table[K, V] | OrderedTable[K, V])
  proc dumpHook*[T: tuple](y: var YamlDumpContext, v: T)
  proc dumpHook*(y: var YamlDumpContext, v: JsonNode)

template dumpSeqImpl*(y: var YamlDumpContext, isEmpty: bool, e, iter, body: untyped) =
  ## dumps a block sequence, body is run for each `e` in `iter` and must dump it
  if isEmpty:
    y.sep
    y.add "[]"
  else:
    if y.ind > 0:
      y.newLineAndIndent
    var first = true
    for e in iter:
      if not first:
        y.newLineAndIndent
      first = false
      y.add "-"
      y.indent:
        body

template dumpMapImpl*(y: var YamlDumpContext, isEmpty: bool, body: untyped) =
  ## dumps a block mapping, body must dump entries using `dumpEntry`
  if isEmpty:
    y.sep
    y.add "{}"
  else:
    if y.ind > 0:
      if y.lastChar == ':':
        y.newLineAndIndent
      else:
        y.add ' '
    var first {.inject.} = true
    body

template dumpEntry*(y: var YamlDumpContext, key: string, body: untyped) =
  ## dumps a mapping entry (to be used inside dumpMapImpl),
  ## key must already be quoted if needed and include ':'
  if not first:
    y.newLineAndIndent
  first = false
  y.add key
  y.indent:
    body

proc quoted*(s: string): string =
  ## a double quoted version of s
  var y = YamlDumpContext()
  y.dumpDoubleQuoted(s)
  y.data

proc keyString*(s: string): string =
  ## a mapping key (quoted if needed) followed by ':'
  (if needsQuotes(s) or '\n' in s: quoted(s) else: s) & ':'

when not defined(nimony):
  # not in Nimony yet: keys of other types (only used by tables)
  proc keyString*[T](k: T): string =
    when T is SomeNumber:
      $k & ':'
    elif compiles($k):
      keyString($k)
    else:
      {.error: "Unsupported type for mapping keys: " & $T.}

proc dumpHook*[T](y: var YamlDumpContext, a: openArray[T]) =
  y.dumpSeqImpl(a.len == 0, e, a):
    y.dumpHook(e)

proc dumpHook*[T](y: var YamlDumpContext, v: set[T]) =
  y.dumpSeqImpl(v.card == 0, e, v):
    y.dumpHook(e)

when not defined(nimony):
  # not in Nimony yet: sets and tables (see nimony.nim)
  proc dumpHook*[T](y: var YamlDumpContext, v: HashSet[T] | OrderedSet[T]) =
    y.dumpSeqImpl(v.len == 0, e, v):
      y.dumpHook(e)

  proc dumpHook*[K, V](y: var YamlDumpContext, v: Table[K, V] | OrderedTable[K, V]) =
    y.dumpMapImpl(v.len == 0):
      for k, e in v.pairs:
        y.dumpEntry(keyString(k)):
          y.dumpHook(e)

when defined(nimony):
  proc dumpHook*[T: object](y: var YamlDumpContext, v: T) =
    ## dumps an object as a mapping (Nimony: no skipHook yet)
    var empty = true
    for k, e in fieldPairs(v):
      empty = false
    y.dumpMapImpl(empty):
      for k, e in fieldPairs(v):
        y.dumpEntry(keyString(k)):
          y.dumpHook(e)
else:
  template dumpFieldsImpl(y: var YamlDumpContext, v: typed) =
    for k, e in v.fieldPairs:
      when compiles(skipHook(typeof(v), k)):
        let skip = skipHook(typeof(v), k)
      else:
        const skip = false
      if not skip:
        const key = keyString(k)
        y.dumpEntry(key):
          y.dumpHook(e)

  proc dumpHook*[T: tuple](y: var YamlDumpContext, v: T) =
    ## dumps a named tuple as a mapping and an unnamed tuple as a sequence
    when T.isNamedTuple:
      y.dumpMapImpl(T.tupleLen == 0):
        y.dumpFieldsImpl(v)
    else:
      y.dumpSeqImpl(T.tupleLen == 0, e, v.fields):
        y.dumpHook(e)

  proc dumpHook*[T: object](y: var YamlDumpContext, v: T) =
    ## dumps an object as a mapping.
    ## fields for which `skipHook(T, fieldName)` is true are not dumped
    var empty = true
    for _ in v.fields:
      empty = false
    y.dumpMapImpl(empty):
      y.dumpFieldsImpl(v)

proc dumpHook*[T](y: var YamlDumpContext, v: ref T) =
  ## dumps a ref, nil is dumped as null
  if v == nil:
    y.sep
    y.add "null"
  else:
    y.dumpHook(v[])

when not defined(nimony):
  # not in Nimony yet: JsonNode values (see nimony.nim)
  proc dumpHook*(y: var YamlDumpContext, v: JsonNode) =
    ## dumps a JsonNode
    if v == nil:
      y.sep
      y.add "null"
      return
    case v.kind
    of JNull:
      y.sep
      y.add "null"
    of JBool:
      y.dumpHook(v.bval)
    of JInt:
      y.dumpHook(v.num)
    of JFloat:
      y.dumpHook(v.fnum)
    of JString:
      y.dumpHook(v.str)
    of JArray:
      y.dumpSeqImpl(v.len == 0, e, v.elems):
        y.dumpHook(e)
    of JObject:
      y.dumpMapImpl(v.len == 0):
        for k, e in v.fields.pairs:
          y.dumpEntry(keyString(k)):
            y.dumpHook(e)

proc toYaml*[T](v: T): string =
  ## dumps a value to yaml
  var y = YamlDumpContext(data: "", ind: 0)
  y.dumpHook(v)
  y.data

when defined(release):
  {.pop.}
