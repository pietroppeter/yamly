when defined(nimony):
  # Nimony: the compatibility layer (see nimony.nim)
  import std / [options, assertions, typetraits, tables, sets, json]
  import nimony
  {.feature: "v2".}   # Nim 2 compatibility: untyped generics and templates, and more
else:
  import std / [strutils, options, typetraits, tables, sets, json]

type
  YamlDumpContext* = object
    data*: string
    ind*: int
    clipEnd: int ## where the last `|` block scalar ended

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

proc escapeOf(s: string, i: int): tuple[len: int, text: string] =
  ## the escape for the character at `s[i]` that some yaml parsers take for a line break, a byte
  ## order mark or a control character (U+0080 to U+009F, U+2028, U+2029, U+FEFF). len 0: none
  result = (len: 0, text: "")
  if s[i] == '\xC2' and i + 1 < s.len and s[i + 1] in {'\x80'..'\x9F'}:
    result = (len: 2, text: "\\x" & toHex(ord(s[i + 1]), 2))
  elif s[i] == '\xE2' and i + 2 < s.len and s[i + 1] == '\x80' and s[i + 2] in {'\xA8', '\xA9'}:
    result = (len: 3, text: (if s[i + 2] == '\xA8': "\\u2028" else: "\\u2029"))
  elif s[i] == '\xEF' and i + 2 < s.len and s[i + 1] == '\xBB' and s[i + 2] == '\xBF':
    result = (len: 3, text: "\\uFEFF")

proc needsQuotes*(s: string): bool =
  ## true if string cannot be dumped as a plain scalar,
  ## either because it would not be valid yaml or because a yaml parser
  ## (1.1 or 1.2) could read it as something which is not a string
  if s.len == 0 or s[0] in indicators or s[0] in {' ', '\t'} or s[s.len - 1] in {' ', '\t', ':'}:
    return true
  if s.startsWith("..."): # the end of a document
    return true
  if s.toLowerAscii in reservedWords:
    return true
  # anything which looks like a number (also sexagesimal 1:20 or version 1.10)
  if s[0] in Digits or s[0] in {'+', '.'} and s.len > 1 and s[1] in Digits or
      s.len > 1 and s[0] == '+' and s[1] == '.':
    return true
  for i, c in s:
    if c < ' ' or c == '\x7F' or c > '\x7F' and s.escapeOf(i).len > 0:
      return true
    if c == ':' and i + 1 < s.len and s[i + 1] == ' ':
      return true
    if c == '#' and i > 0 and s[i - 1] == ' ':
      return true
  false

proc dumpDoubleQuoted*(y: var YamlDumpContext, s: string) =
  ## dumps a double quoted string escaping as needed
  y.add '"'
  var skip = 0
  for i, c in s:
    if skip > 0:
      dec skip
      continue
    if c > '\x7F':
      let esc = s.escapeOf(i)
      if esc.len > 0:
        y.add esc.text
        skip = esc.len - 1
        continue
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
  if '\n' notin s or s.strip(chars = {'\n'}).len == 0 or s.endsWith("\n\n"):
    return false
  # the first line with text gives the indentation: it can't start with a space
  if s.strip(trailing = false, chars = {'\n'})[0] in {' ', '\t'}:
    return false
  for i, c in s:
    if c > '\x7F' and s.escapeOf(i).len > 0:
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
  if s.endsWith('\n'):
    y.clipEnd = y.data.len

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

proc dumpHook*[T: distinct](y: var YamlDumpContext, v: T) =
  y.dumpHook(distinctBase(T)(v))

proc dumpHook*[T](y: var YamlDumpContext, a: openArray[T])
proc dumpHook*[T](y: var YamlDumpContext, v: set[T])
proc dumpHook*[T: object](y: var YamlDumpContext, v: T)
proc dumpHook*[T](y: var YamlDumpContext, v: ref T)
when defined(nimony): # (Nimony's HashSet wants `T: Keyable`)
  proc dumpHook*[T: Keyable](y: var YamlDumpContext, v: HashSet[T])
else:
  proc dumpHook*[T](y: var YamlDumpContext, v: HashSet[T])
  proc dumpHook*[T](y: var YamlDumpContext, v: OrderedSet[T])
proc dumpHook*(y: var YamlDumpContext, v: JsonNode)
proc dumpHook*[K, V](y: var YamlDumpContext, v: Table[K, V])
proc dumpHook*[K, V](y: var YamlDumpContext, v: OrderedTable[K, V])
proc dumpHook*[T: tuple](y: var YamlDumpContext, v: T)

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

when defined(nimony):
  proc keyString*[T](k: T): string =
    ## a mapping key of another type than string (a table's)
    when T is SomeNumber:
      $k & ':'
    else:
      keyString($k)

  proc keyString*[T: distinct](k: T): string =
    ## a mapping key of a distinct type: as its base type
    keyString(distinctBase(T)(k))
else:
  proc keyString*[T](k: T): string =
    ## a mapping key of another type than string (a table's)
    when T is SomeNumber:
      $k & ':'
    elif T is Option:
      {.error: "yammy: an Option can't be the key of a table in yaml.".}
    elif T is distinct: # (not an overload: Nim 1.6 finds it ambiguous)
      keyString(distinctBase(T)(k))
    else:
      keyString($k)

proc dumpHook*[T](y: var YamlDumpContext, a: openArray[T]) =
  y.dumpSeqImpl(a.len == 0, e, a):
    y.dumpHook(e)

proc dumpHook*[T](y: var YamlDumpContext, v: set[T]) =
  y.dumpSeqImpl(v.card == 0, e, v):
    y.dumpHook(e)

when defined(nimony):
  proc dumpHook*[T: Keyable](y: var YamlDumpContext, v: HashSet[T]) =
    y.dumpSeqImpl(v.len == 0, e, v):
      y.dumpHook(e)
else:
  proc dumpHook*[T](y: var YamlDumpContext, v: HashSet[T]) =
    y.dumpSeqImpl(v.len == 0, e, v):
      y.dumpHook(e)

  proc dumpHook*[T](y: var YamlDumpContext, v: OrderedSet[T]) =
    # Nimony's std/sets has no OrderedSet yet
    y.dumpSeqImpl(v.len == 0, e, v):
      y.dumpHook(e)

template dumpTableImpl(y: var YamlDumpContext, v: untyped) =
  y.dumpMapImpl(v.len == 0):
    for k, e in v.pairs:
      y.dumpEntry(keyString(k)):
        y.dumpHook(e)

proc dumpHook*[K, V](y: var YamlDumpContext, v: Table[K, V]) =
  y.dumpTableImpl(v)

proc dumpHook*[K, V](y: var YamlDumpContext, v: OrderedTable[K, V]) =
  y.dumpTableImpl(v)

proc fieldCount[T](v: T): int =
  ## the number of fields of an object or tuple
  result = 0
  for k, e in fieldPairs(v):
    inc result

proc dumpFields[T](y: var YamlDumpContext, v: T, first: var bool) =
  ## dumps the fields of an object or named tuple as mapping entries.
  ## fields for which `skipHook(T, fieldName)` is true are not dumped
  for k, e in fieldPairs(v):
    when compiles(skipHook(T, k)):
      let skip = skipHook(T, k)
    else:
      let skip = false
    if not skip:
      y.dumpEntry(keyString(k)):
        y.dumpHook(e)

proc isNamed[T: tuple](v: T): bool =
  ## a named tuple (`tuple[a: int]`), not `(int, string)`
  when defined(nimony):
    # no isNamedTuple in Nimony's typetraits yet: unnamed fields are called Field0, Field1...
    result = true
    for name, e in fieldPairs(v):
      result = name != "Field0"
      break
  else:
    T.isNamedTuple

proc dumpHook*[T: tuple](y: var YamlDumpContext, v: T) =
  ## dumps a named tuple as a mapping and an unnamed tuple as a sequence
  if v.isNamed:
    y.dumpMapImpl(v.fieldCount == 0):
      y.dumpFields(v, first)
  else:
    # dumpSeqImpl, written out: the entries have different types
    if v.fieldCount == 0:
      y.sep
      y.add "[]"
    else:
      if y.ind > 0:
        y.newLineAndIndent
      var first = true
      for k, e in fieldPairs(v):
        if not first:
          y.newLineAndIndent
        first = false
        y.add "-"
        y.indent:
          y.dumpHook(e)

proc dumpHook*[T: object](y: var YamlDumpContext, v: T) =
  ## dumps an object as a mapping.
  ## fields for which `skipHook(T, fieldName)` is true are not dumped
  y.dumpMapImpl(v.fieldCount == 0):
    y.dumpFields(v, first)

proc dumpHook*[T](y: var YamlDumpContext, v: ref T) =
  ## dumps a ref, nil is dumped as null
  if v == nil:
    y.sep
    y.add "null"
  else:
    y.dumpHook(v[])

when defined(nimony):
  proc dumpHook*(y: var YamlDumpContext, v: JsonNode) =
    ## dumps a node of Nimony's JSON (`tree.root` for a whole JsonTree)
    case v.kind
    of JNull:
      y.sep
      y.add "null"
    of JBool:
      y.dumpHook(v.getBool)
    of JInt:
      y.dumpHook(v.getInt)
    of JFloat:
      y.dumpHook(v.getFloat)
    of JString:
      y.dumpHook(v.getStr)
    of JArray:
      y.dumpSeqImpl(v.len == 0, e, v.items):
        y.dumpHook(e)
    of JObject:
      y.dumpMapImpl(v.len == 0):
        for k, e in v.pairs:
          y.dumpEntry(keyString(k)):
            y.dumpHook(e)
else:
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
  ## dumps a value to yaml. Strings must be UTF-8: yaml has no way to write other bytes
  var y = YamlDumpContext(data: "", ind: 0)
  y.dumpHook(v)
  if y.clipEnd == y.data.len and y.data.len > 0:
    y.data.add '\n' # the text ends with a newline: some parsers want to see it
  y.data

when defined(release):
  {.pop.}
