when defined(nimony):
  # Nimony: the compatibility layer, and every proc may raise (see nimony.nim)
  import std / [options, typetraits, assertions, unicode, tables, sets, json]
  import nimony
  {.feature: "v2".}   # Nim 2 compatibility: untyped generics and templates, and more
else:
  import std / [strutils, options, typetraits, tables, sets, json, macros, enumutils]
  from std / unicode import Rune, toUTF8

type
  YamlOwner* = enum
    ## what introduced the value being parsed
    ownerKey  ## a mapping key (`key: value`)
    ownerDash ## a block sequence entry (`- value`)
    ownerTop  ## the start of the document
  YamlIssue* = object
    ## An error as data: what went wrong and where. `msg == ""` means no error.
    msg*: string     ## the problem, without its position
    line*: int       ## 1-based (0 when there is no error)
    column*: int     ## 1-based, in characters (UTF-8 code points), at the start of the token
    offset*: int     ## byte offset in the input
    path*: string    ## where in the document, like `servers[1].port` ("" for the top level)
    snippet*: string ## the line with the error and a caret under the column
  YamlParseContext* = object
    data*: string
    idx*: int
    ind*: int ## column of the owner (key or dash) of the current value, -1 at top level
    owner*: YamlOwner
    flow*: int ## nesting depth of flow collections (`[...]` and `{...}`)
    strict*: bool ## unknown keys of an object (or named tuple) are an error
    raw: bool ## `data` is the text of one scalar (a table key, already parsed), not yaml
    tok*: int ## offset where the last scalar or key started: errors about it point there
    path*: seq[string] ## the keys and `[i]` indices that lead to the current value
    issue*: YamlIssue ## the last error (Nimony raises a bare ValueError: read it here)
when not defined(nimony):
  type YamlError* = object of ValueError
    issue*: YamlIssue ## the same error as data: line, column, path, snippet

const bom = "\xEF\xBB\xBF"

proc bomLen(s: string): int =
  ## the length of the byte order mark `s` starts with (0 if none): some Windows editors add one
  if s.len >= 3 and s[0] == bom[0] and s[1] == bom[1] and s[2] == bom[2]: 3 else: 0

proc newYamlParseContext*(data: string, strict = false): YamlParseContext =
  ## a context to parse `data` from its start (after a byte order mark, if there is one)
  YamlParseContext(data: data, idx: bomLen(data), ind: -1, owner: ownerTop, strict: strict)

template ch*(y: YamlParseContext): char = y.data[y.idx]

template hasChar*(y: YamlParseContext): bool = y.idx < y.data.len

template inc*(y: var YamlParseContext) = inc y.idx

proc peek*(y: YamlParseContext, offset = 0): char =
  ## char at offset from current position, '\0' when out of data
  let i = y.idx + offset
  if i >= 0 and i < y.data.len: y.data[i] else: '\0'

proc col*(y: YamlParseContext): int =
  ## column of current position (0-based, in bytes: for indentation)
  var i = y.idx - 1
  while i >= 0 and y.data[i] notin {'\n', '\r'}:
    dec i
  result = y.idx - i - 1
  if i < 0 and result >= 3:
    result -= bomLen(y.data)

proc atLineStart*(y: YamlParseContext): bool =
  ## true if only spaces precede current position on its line
  var i = y.idx - 1
  while i >= 0 and y.data[i] == ' ':
    dec i
  i < 0 or y.data[i] in {'\n', '\r'} or i == 2 and bomLen(y.data) == 3

proc line*(y: YamlParseContext): int =
  ## line number (starting from 1) of current position
  result = 1
  for i in 0 ..< min(y.idx, y.data.len):
    if y.data[i] == '\n':
      inc result

proc pathString*(path: seq[string]): string =
  ## `@["servers", "[1]", "port"]` is `servers[1].port`
  result = ""
  for p in path:
    if result.len > 0 and p.len > 0 and p[0] != '[':
      result.add '.'
    result.add p

proc issueAt*(data: string, at: int, msg: string, path = ""): YamlIssue =
  ## the issue `msg` at byte offset `at` of `data`, with its line, column and snippet
  let at = max(0, min(at, data.len))
  var
    line = 1
    start = bomLen(data)
  for i in 0 ..< at:
    if data[i] == '\n':
      inc line
      start = i + 1
  var stop = start
  while stop < data.len and data[stop] notin {'\n', '\r'}:
    inc stop
  var column = 1
  for i in start ..< min(at, stop):
    if (ord(data[i]) and 0xC0) != 0x80: # count UTF-8 code points, not bytes
      inc column
  let num = $line
  var snippet = " " & num & " | " & data[start ..< stop] & "\n " & ' '.repeat(num.len) & " | "
  snippet.add ' '.repeat(column - 1)
  snippet.add '^'
  YamlIssue(msg: msg, line: line, column: column, offset: at, path: path, snippet: snippet)

proc `$`*(e: YamlIssue): string =
  ## `line 3, column 7, at port: Invalid integer: eighty`, then the snippet; "" if no error
  if e.msg.len == 0:
    return ""
  result = "line " & $e.line & ", column " & $e.column
  if e.path.len > 0:
    result.add ", at " & e.path
  result.add ": " & e.msg & "\n" & e.snippet

proc frontMatterStart(s: string): int =
  ## offset of the line after the opening `---` of a front matter, -1 if there is none
  let b = bomLen(s)
  if not s.continuesWith("---", b):
    return -1
  var i = b + 3
  while i < s.len and s[i] in {' ', '\t'}:
    inc i
  if i > b + 3 and i < s.len and s[i] == '#': # a comment doesn't count
    while i < s.len and s[i] notin {'\n', '\r'}:
      inc i
  if i < s.len and s[i] == '\r':
    inc i
  if i < s.len and s[i] == '\n':
    return i + 1
  -1

proc afterLine(s: string, i: int): int =
  ## offset of the start of the line after the one at offset i
  result = i
  while result < s.len and s[result] notin {'\n', '\r'}:
    inc result
  if result < s.len and s[result] == '\r':
    inc result
  if result < s.len and s[result] == '\n':
    inc result

proc splitFrontMatter*(s: string, yaml, body: var string): bool =
  ## splits `s` into its front matter (`yaml`, without the `---` lines) and `body`.
  ## Returns false (yaml = "", body = s) if `s` has no front matter or it is not closed.
  ## Only looks for the closing line, does not parse: `splitFrontMatter(s, T)` parses it too.
  yaml = ""
  body = s
  let start = frontMatterStart(s)
  if start < 0:
    return false
  var i = start
  while i < s.len:
    if (s.continuesWith("---", i) or s.continuesWith("...", i)) and
        (i + 3 == s.len or s[i + 3] in {' ', '\t', '\n', '\r'}):
      yaml = s[start ..< i]
      body = s[afterLine(s, i) ..< s.len]
      return true
    i = afterLine(s, i)
  false

proc fieldMatches*(field, key: string): bool =
  ## yaml key matches a nim field if equal or equal up to style (snake_case, kebab-case):
  ## Nim's rule (the first character exact, then no case and no `_`), with `-` read as `_`.
  ## Compares in place: it runs for every field and every key.
  if field == key: return true
  if field.len == 0 or key.len == 0: return false
  if field[0] != (if key[0] == '-': '_' else: key[0]): return false
  var
    i = 1
    j = 1
  while true:
    while i < field.len and field[i] == '_': inc i
    while j < key.len and key[j] in {'_', '-'}: inc j
    if i == field.len or j == key.len:
      return i == field.len and j == key.len
    if toLowerAscii(field[i]) != toLowerAscii(key[j]): return false
    inc i
    inc j

when defined(nimony):
  {.push raises.} # from here on every proc may raise (the helpers above never do)

when defined(nimony):
  template errorAt*(y: var YamlParseContext, at: int, msg: string) =
    ## raises the error `msg` at offset `at`.
    ## Nimony raises error codes, not objects: the issue stays in the context.
    y.issue = issueAt(y.data, at, msg, pathString(y.path))
    raise ValueError
else:
  template errorAt*(y: var YamlParseContext, at: int, msg: string) =
    ## raises a YamlError with the issue `msg` at offset `at`
    y.issue = issueAt(y.data, at, msg, pathString(y.path))
    var e = newException(YamlError, $y.issue)
    e.issue = y.issue
    raise e

template error*(y: var YamlParseContext, msg: string) =
  ## raises the error `msg` at the current position
  y.errorAt(y.idx, msg)

template errorTok*(y: var YamlParseContext, msg: string) =
  ## raises the error `msg` at the start of the last scalar or key
  y.errorAt(y.tok, msg)

when defined(nimony):
  template attempt(body, otherwise: untyped) =
    ## try body, run otherwise on any error (Nimony: errors are codes, `except:` catches them)
    try: body
    except: otherwise
else:
  template attempt(body, otherwise: untyped) =
    ## try body, run otherwise on any error
    try: body
    except CatchableError: otherwise

const
  lineBreaks = {'\n', '\r'}
  flowIndicators = {',', '[', ']', '{', '}'}

when defined(release):
  {.push checks: off, inline.}

proc eatSpace*(y: var YamlParseContext): int =
  ## consumes whitespace (only space, no tabs, no newline!)
  ## and returns how much it has eaten
  let idx = y.idx
  while y.hasChar and y.ch == ' ':
    inc y.idx
  y.idx - idx

proc eatLine(y: var YamlParseContext) =
  ## consumes everything up to (and including) the next line break
  while y.hasChar and y.ch notin lineBreaks:
    inc y
  if y.hasChar and y.ch == '\r':
    inc y
  if y.hasChar and y.ch == '\n':
    inc y

proc eatSpaceAndComments*(y: var YamlParseContext): int =
  ## eats away space, newlines and comments and returns how much it has eaten
  ## it does NOT change y's indentation
  let idx = y.idx
  while y.hasChar:
    case y.ch
    of ' ', '\n', '\r':
      inc y
    of '\t':
      y.error("Tabs are not allowed as whitespace.")
    of '#':
      if y.idx > 0 and y.data[y.idx - 1] notin {' ', '\t', '\n', '\r'}:
        y.error("A comment needs a space before '#'.")
      while y.hasChar and y.ch notin lineBreaks:
        inc y
    else:
      break
  y.idx - idx

proc isDocMarker*(y: YamlParseContext): bool =
  ## true if at a document start (`---`) or end (`...`) marker
  (y.idx == 0 or y.data[y.idx - 1] in {'\n', '\r'} or y.idx == 3 and bomLen(y.data) == 3) and y.idx + 2 < y.data.len and
    y.data[y.idx .. y.idx + 2] in ["---", "..."] and
    y.peek(3) in {' ', '\t', '\n', '\r', '\0'}

proc isDash*(y: YamlParseContext): bool =
  ## true if at a block sequence entry indicator
  y.hasChar and y.ch == '-' and y.peek(1) in {' ', '\t', '\n', '\r', '\0'}

proc atValueEnd*(y: YamlParseContext): bool =
  ## to be called after eatSpaceAndComments,
  ## true if there is no value to parse at current position (empty value)
  if not y.hasChar or y.isDocMarker:
    return true
  if y.flow > 0:
    return y.ch in {',', ']', '}'}
  if y.atLineStart and y.col <= y.ind:
    # a block sequence is allowed at the same indentation of its key
    return not (y.col == y.ind and y.owner == ownerKey and y.isDash)
  false

proc atScalarEnd(y: YamlParseContext, start: int): bool =
  ## true if a plain scalar (started at start) ends at current position
  let c = y.ch
  if c in lineBreaks:
    return true
  if c == ':' and (y.peek(1) in {' ', '\t', '\n', '\r', '\0'} or
      (y.flow > 0 and y.peek(1) in flowIndicators)):
    return true
  if c == '#' and y.idx > start and y.data[y.idx - 1] in {' ', '\t'}:
    return true
  if y.flow > 0 and c in flowIndicators:
    return true
  false

proc parsePlainLine(y: var YamlParseContext): string =
  ## parses a single line plain scalar (stripped of trailing whitespace)
  let start = y.idx
  while y.hasChar:
    if y.ch in {':', '#'} + lineBreaks + flowIndicators and y.atScalarEnd(start): # (only these can end it)
      break
    inc y
  if y.hasChar and y.ch == '#' and y.data[y.idx - 1] == '\t':
    y.errorAt(y.idx - 1, "Tabs are not allowed as whitespace.")
  var last = y.idx - 1
  while last >= start and y.data[last] in {' ', '\t'}:
    dec last
  y.data.substr(start, last)

proc parseSymbol*(y: var YamlParseContext): string =
  ## parses a single line plain scalar and returns it
  ## used for numbers, booleans and null
  if y.raw:
    y.tok = 0
    y.idx = y.data.len
    return y.data
  discard y.eatSpaceAndComments
  y.tok = y.idx
  if y.atValueEnd:
    y.error("Expected a value, found nothing.")
  if y.ch in {'"', '\''}:
    y.error("Expected a plain value, found a quoted string.")
  y.parsePlainLine

proc parsePlain(y: var YamlParseContext): string =
  ## parses a plain scalar which might span multiple lines
  result = y.parsePlainLine
  while true:
    # continuation lines must be more indented than the owner
    let save = y.idx
    if not y.hasChar or y.ch notin lineBreaks:
      break
    var breaks = 0
    while y.hasChar and y.ch in {' ', '\n', '\r'}:
      if y.ch == '\n' or (y.ch == '\r' and y.peek(1) != '\n'):
        inc breaks
      inc y
    if not y.hasChar or y.ch in {'#', '\t'} or y.col <= y.ind or y.isDocMarker or
        y.atScalarEnd(y.idx):
      y.idx = save
      break
    let next = y.parsePlainLine
    if breaks == 1:
      result.add ' '
    else:
      result.add '\n'.repeat(breaks - 1)
    result.add next

proc foldLineBreak(y: var YamlParseContext, s: var string, keep: int, escaped = false) =
  ## folds line breaks inside a quoted scalar:
  ## a single break becomes a space, n breaks become n-1 newlines.
  ## trailing whitespace (after position keep) is removed.
  ## In block style the next lines must be indented more than the owner (with spaces),
  ## and can't be a document marker.
  ## An `escaped` break (after a backslash) adds no space, only the newlines of empty lines.
  var i = s.len
  while i > keep and s[i - 1] in {' ', '\t'}:
    dec i
  s.setLen i
  var breaks = 0
  while y.hasChar and y.ch in {' ', '\t', '\n', '\r'}:
    if y.ch == '\n' or (y.ch == '\r' and y.peek(1) != '\n'):
      inc breaks
      inc y
      if y.flow == 0:
        if y.isDocMarker:
          y.error("A document marker inside a quoted string.")
        var spaces = 0
        while y.peek(spaces) == ' ':
          inc spaces
        if spaces <= y.ind and y.peek(spaces) notin {'\n', '\r', '\0'}:
          y.errorAt(y.idx + spaces, "Bad indentation of a quoted string: indent its lines more than its key or dash.")
    else:
      inc y
  if breaks == 1:
    if not escaped:
      s.add ' '
  else:
    s.add '\n'.repeat(breaks - 1)

proc parseHexChar(y: var YamlParseContext, n: int): int =
  result = 0
  for _ in 1 .. n:
    inc y
    if not y.hasChar:
      y.error("Unterminated escape sequence.")
    let c = y.ch
    let d =
      case c
      of '0'..'9': ord(c) - ord('0')
      of 'a'..'f': ord(c) - ord('a') + 10
      of 'A'..'F': ord(c) - ord('A') + 10
      else:
        y.error("Invalid hex digit in escape sequence.")
    # (no code point is above 0x10FFFF: stop growing there, 8 digits don't fit an int32)
    result = min(result * 16 + d, 0x110000)

proc parseUnicodeEscape(y: var YamlParseContext, n: int): string =
  ## the character of `\xHH`, `\uHHHH` or `\UHHHHHHHH`, current char must be the `x`, `u` or `U`.
  ## Two `\u` can be a surrogate pair, as JSON writes the characters above U+FFFF
  let start = y.idx - 1
  var c = y.parseHexChar(n)
  if n == 4 and c >= 0xD800 and c <= 0xDBFF and y.peek(1) == '\\' and y.peek(2) == 'u':
    inc y.idx, 2
    let low = y.parseHexChar(4)
    if low >= 0xDC00 and low <= 0xDFFF:
      c = 0x10000 + (c - 0xD800) * 0x400 + (low - 0xDC00)
  if c > 0x10FFFF or c >= 0xD800 and c <= 0xDFFF:
    y.errorAt(start, "Invalid escape sequence: not a Unicode character.")
  toUTF8(Rune(c))

proc parseDoubleQuoted*(y: var YamlParseContext): string =
  ## parses a double quoted string (with escapes), current char must be `"`
  result = ""
  let start = y.idx
  inc y
  var keep = 0 # escaped chars are not stripped when folding lines
  while true:
    if not y.hasChar:
      y.errorAt(start, "Unterminated double quoted string.")
    case y.ch
    of '"':
      inc y
      break
    of '\\':
      inc y
      if not y.hasChar:
        y.errorAt(start, "Unterminated double quoted string.")
      case y.ch
      of '0': result.add '\0'
      of 'a': result.add '\a'
      of 'b': result.add '\b'
      of 't', '\t': result.add '\t'
      of 'n': result.add '\n'
      of 'v': result.add '\v'
      of 'f': result.add '\f'
      of 'r': result.add '\r'
      of 'e': result.add '\e'
      of ' ': result.add ' '
      of '"': result.add '"'
      of '/': result.add '/'
      of '\\': result.add '\\'
      of 'N': result.add "\u0085"
      of '_': result.add " "
      of 'L': result.add " "
      of 'P': result.add " "
      of 'x': result.add y.parseUnicodeEscape(2)
      of 'u': result.add y.parseUnicodeEscape(4)
      of 'U': result.add y.parseUnicodeEscape(8)
      of '\n', '\r':
        # escaped line break: lines are joined without space
        y.foldLineBreak(result, result.len, escaped = true)
        keep = result.len
        continue
      else:
        y.error("Invalid escape sequence: \\" & y.ch)
      inc y
      keep = result.len
    of '\n', '\r':
      y.foldLineBreak(result, keep)
    else: # a run of plain characters, copied at once
      var j = y.idx + 1
      while j < y.data.len and y.data[j] notin {'"', '\\', '\n', '\r'}:
        inc j
      if result.len == 0: result = y.data.substr(y.idx, j - 1)
      else: result.add y.data.substr(y.idx, j - 1)
      y.idx = j

proc parseSingleQuoted*(y: var YamlParseContext): string =
  ## parses a single quoted string, current char must be `'`
  result = ""
  let start = y.idx
  inc y
  while true:
    if not y.hasChar:
      y.errorAt(start, "Unterminated single quoted string.")
    case y.ch
    of '\'':
      if y.peek(1) == '\'':
        result.add '\''
        inc y.idx, 2
      else:
        inc y
        break
    of '\n', '\r':
      y.foldLineBreak(result, 0)
    else:
      result.add y.ch
      inc y

proc parseBlockScalar*(y: var YamlParseContext): string =
  ## parses a literal (`|`) or folded (`>`) block scalar
  result = ""
  let literal = y.ch == '|'
  inc y
  var
    chomp = ' ' # ' ' clip, '-' strip, '+' keep
    explicitInd = 0
  while y.hasChar:
    case y.ch
    of '-', '+':
      if chomp != ' ': break
      chomp = y.ch
    of '1'..'9':
      if explicitInd != 0: break
      explicitInd = ord(y.ch) - ord('0')
    else:
      break
    inc y
  discard y.eatSpace
  if y.hasChar and y.ch == '#' and y.data[y.idx - 1] == ' ':
    while y.hasChar and y.ch notin lineBreaks:
      inc y
  if y.hasChar and y.ch notin lineBreaks:
    y.error("Unexpected content after block scalar indicator.")
  y.eatLine
  var
    contentInd = if explicitInd > 0: max(y.ind, 0) + explicitInd else: -1
    lines: seq[string] = @[]
    leadingSpaces = 0 # the most spaces on an empty line before the first content line
  while y.hasChar:
    let lineStart = y.idx
    let sp = y.eatSpace
    if not y.hasChar or y.ch in lineBreaks:
      # empty line
      lines.add(if contentInd >= 0 and sp > contentInd: spaces(sp - contentInd) else: "")
      if contentInd < 0:
        leadingSpaces = max(leadingSpaces, sp)
      y.eatLine
      continue
    if contentInd < 0:
      contentInd = sp
      if leadingSpaces > sp and sp > y.ind:
        y.errorAt(lineStart + sp, "A block scalar's first line can't be less indented than " &
          "the empty lines before it.")
    if sp < contentInd or sp <= y.ind or (sp == 0 and y.isDocMarker):
      y.idx = lineStart
      break
    let start = lineStart + contentInd
    y.eatLine
    var stop = y.idx
    while stop > start and y.data[stop - 1] in lineBreaks:
      dec stop
    lines.add y.data[start ..< stop]
  # separate trailing empty lines
  var last = lines.high
  while last >= 0 and lines[last].len == 0:
    dec last
  let trailing = lines.len - 1 - last
  if last < 0:
    return (if chomp == '+': '\n'.repeat(trailing) else: "")
  if literal:
    result = lines[0 .. last].join("\n")
  else:
    # folding: a line break between two plain lines is a space, empty lines between them are
    # newlines; around a more indented ("spaced") line the line break is kept
    var first = 0
    while lines[first].len == 0:
      result.add '\n'
      inc first
    result.add lines[first]
    var prev = first
    for i in first + 1 .. last:
      let l = lines[i]
      if l.len == 0:
        continue
      let empties = i - prev - 1
      if l[0] in {' ', '\t'} or lines[prev][0] in {' ', '\t'}:
        result.add '\n'.repeat(empties + 1)
      elif empties > 0:
        result.add '\n'.repeat(empties)
      else:
        result.add ' '
      result.add l
      prev = i
  case chomp
  of '-': discard
  of '+': result.add '\n'.repeat(trailing + 1)
  else: result.add '\n'

proc parseHook*(y: var YamlParseContext, v: var string) =
  ## parses a string (plain, quoted or block scalar); an empty value gives ""
  if y.raw:
    y.tok = 0
    y.idx = y.data.len
    v = y.data
    return
  discard y.eatSpaceAndComments
  y.tok = y.idx
  if y.atValueEnd:
    v = ""
    return
  case y.ch
  of '"':
    v = y.parseDoubleQuoted
  of '\'':
    v = y.parseSingleQuoted
  of '|', '>':
    if y.flow > 0:
      y.error("Block scalars are not allowed inside flow collections.")
    v = y.parseBlockScalar
  of '[', '{':
    y.error("Expected a string, found a flow collection.")
  of '&', '*', '!', '%', '@', '`':
    y.error("Invalid start of a plain string: '" & y.ch & "' (anchors, aliases, tags and directives are not supported).")
  of ',', ']', '}':
    y.error("A plain string can't start with '" & y.ch & "': quote it.")
  of '-', '?', ':':
    if y.peek(1) in {' ', '\t', '\n', '\r', '\0'} or y.flow > 0 and y.peek(1) in flowIndicators:
      y.error("Expected a string, found '" & y.ch & "' indicator.")
    v = y.parsePlain
  else:
    v = y.parsePlain
  if y.flow == 0 and y.hasChar and y.ch == ':':
    y.errorTok("Expected a string, found a mapping. Quote it if ':' is part of the text.")

proc parseHook*(y: var YamlParseContext, v: var char) =
  ## parses a string made of a single char
  var s = ""
  y.parseHook(s)
  if s.len != 1:
    y.errorTok("Expected a single char (one byte, so ASCII), found: " & s)
  v = s[0]

proc parseIntLit(s: string, neg: var bool, mag: var BiggestUInt): bool =
  ## parses an integer literal (decimal, 0x hex, 0o octal, 0b binary, with optional _)
  var i = 0
  if i < s.len and s[i] in {'+', '-'}:
    neg = s[i] == '-'
    inc i
  var base: BiggestUInt = 10 # BiggestUInt is uint32 on JS with Nim 1.6
  if i + 1 < s.len and s[i] == '0' and s[i + 1] in {'x', 'X', 'o', 'O', 'b', 'B'}:
    base = case s[i + 1]
      of 'x', 'X': BiggestUInt(16)
      of 'o', 'O': BiggestUInt(8)
      else: BiggestUInt(2)
    inc i, 2
  var any = false
  while i < s.len:
    let c = s[i]
    inc i
    if c == '_' and any and s[i - 2] != '_' and i < s.len: # between two digits
      continue
    let d = case c
      of '0'..'9': BiggestUInt(ord(c) - ord('0'))
      of 'a'..'f': BiggestUInt(ord(c) - ord('a') + 10)
      of 'A'..'F': BiggestUInt(ord(c) - ord('A') + 10)
      else: return false
    if d >= base or mag > (high(BiggestUInt) - d) div base:
      return false
    mag = mag * base + d
    any = true
  any

proc parseHook*[T: SomeInteger](y: var YamlParseContext, v: var T) =
  ## parses an integer (decimal, 0x hex, 0o octal or 0b binary)
  let s = y.parseSymbol
  var
    neg = false
    mag: BiggestUInt = 0
  if not parseIntLit(s, neg, mag):
    y.errorTok("Invalid integer: " & s)
  # (compared as BiggestUInt or BiggestInt: T can be a range, also one without 0)
  when v is SomeUnsignedInt:
    if neg and mag > 0 or mag > BiggestUInt(high(typeof(v))) or mag < BiggestUInt(low(typeof(v))):
      y.errorTok("Integer out of range: " & s)
    v = typeof(v)(mag)
  else:
    if mag > BiggestUInt(high(BiggestInt)) + (if neg: BiggestUInt(1) else: BiggestUInt(0)):
      y.errorTok("Integer out of range: " & s)
    let n =
      if mag == 0: BiggestInt(0)
      elif neg: -BiggestInt(mag - 1) - 1
      else: BiggestInt(mag)
    if n < BiggestInt(low(typeof(v))) or n > BiggestInt(high(typeof(v))):
      y.errorTok("Integer out of range: " & s)
    v = typeof(v)(n)

proc isFloatLit(s: string): bool =
  ## true if s matches yaml 1.2 core schema float
  ## [-+]? ( \. [0-9]+ | [0-9]+ ( \. [0-9]* )? ) ( [eE] [-+]? [0-9]+ )?
  var i = 0
  if i < s.len and s[i] in {'+', '-'}:
    inc i
  var digits = 0
  while i < s.len and s[i] in Digits:
    inc i
    inc digits
  if i < s.len and s[i] == '.':
    inc i
    while i < s.len and s[i] in Digits:
      inc i
      inc digits
  if digits == 0:
    return false
  if i < s.len and s[i] in {'e', 'E'}:
    inc i
    if i < s.len and s[i] in {'+', '-'}:
      inc i
    var expDigits = 0
    while i < s.len and s[i] in Digits:
      inc i
      inc expDigits
    if expDigits == 0:
      return false
  i == s.len

proc noUnderscores(s: string): string =
  ## `s` without the `_` between two digits (any other `_` stays, and makes it no number)
  result = ""
  for i, c in s:
    if c == '_' and i > 0 and i + 1 < s.len and s[i - 1] in Digits and s[i + 1] in Digits:
      continue
    result.add c

proc parseHook*[T: SomeFloat](y: var YamlParseContext, v: var T) =
  ## parses a float (also .inf, -.inf and .nan)
  let s = y.parseSymbol
  case s
  of ".inf", ".Inf", ".INF", "+.inf", "+.Inf", "+.INF":
    v = Inf
  of "-.inf", "-.Inf", "-.INF":
    v = NegInf
  of ".nan", ".NaN", ".NAN":
    v = NaN
  else:
    let digits = noUnderscores(s)
    if not isFloatLit(digits):
      y.errorTok("Invalid float: " & s)
    let f = parseFloat(digits)
    v = typeof(v)(f)
    let back = float(v)
    if back == Inf or back == NegInf:
      y.errorTok("Float out of range: " & s)

proc parseHook*(y: var YamlParseContext, v: var bool) =
  ## parses a bool, only true and false (also capitalized or uppercase) are valid
  let s = y.parseSymbol
  case s
  of "true", "True", "TRUE":
    v = true
  of "false", "False", "FALSE":
    v = false
  else:
    y.errorTok("Invalid bool (expected true or false): " & s)

when defined(nimony):
  template enumValues(T: untyped): untyped = T
else:
  iterator enumValues[T: enum](x: typedesc[T]): T =
    ## the values of an enum, also of one with holes
    when T is HoleyEnum:
      for e in enumutils.items(T): yield e
    else:
      for e in low(T) .. high(T): yield e

proc parseHook*[T: enum](y: var YamlParseContext, v: var T) =
  ## parses an enum from its name (style insensitive) or from its ordinal value
  var s = ""
  y.parseHook(s)
  attempt:
    v = parseEnum[T](s)
  do:
    var
      neg = false
      mag: BiggestUInt = 0
      found = false
      names = ""
    let isInt = parseIntLit(s, neg, mag) and mag <= BiggestUInt(high(int32))
    let n = if not isInt: 0 elif neg: -int(mag) else: int(mag)
    for e in enumValues(T):
      if isInt and ord(e) == n:
        v = e
        found = true
      if names.len > 0: names.add ", "
      names.add $e
    if not found:
      y.errorTok("Invalid value for enum " & $T & ": " & s & ". Expected one of: " & names & ".")

proc skipNull*(y: var YamlParseContext): bool =
  ## to be called after eatSpaceAndComments, consumes a null value
  ## (null, Null, NULL, ~ or an empty value) and returns true if found
  if y.raw:
    result = y.data in ["", "null", "Null", "NULL", "~"]
    if result:
      y.idx = y.data.len
    return
  if y.atValueEnd:
    return true
  if y.ch notin {'n', 'N', '~'}:
    return false
  # the whole scalar must be null: not `null island`, nor a key `null: 1`
  let save = y.idx
  result = y.parsePlain in ["null", "Null", "NULL", "~"] and not (y.hasChar and y.ch == ':')
  if not result:
    y.idx = save

proc parseHook*[T](y: var YamlParseContext, v: var Option[T]) =
  ## parses an optional value, null or empty value gives none
  discard y.eatSpaceAndComments
  if y.skipNull:
    v = none[T]()
  else:
    var x = default(T)
    y.parseHook(x)
    v = some(x)

proc parseHook*[T: distinct](y: var YamlParseContext, v: var T) =
  ## parses a distinct type as its base type
  var x = default(distinctBase(T))
  y.parseHook(x)
  v = T(x)

proc parseKey*(y: var YamlParseContext): string =
  ## parses a mapping key (plain or quoted) and the following `:`
  var quoted = true
  y.tok = y.idx
  case y.ch
  of '"':
    result = y.parseDoubleQuoted
  of '\'':
    result = y.parseSingleQuoted
  of '?':
    y.error("Complex mapping keys (?) are not supported.")
  of '[', '{', '|', '>', '&', '*', '!', '%', '@', '`':
    if y.ch == '{' and y.peek(-1) == '{': # `{{`: the outer brace opened a flow mapping
      y.errorAt(y.idx - 1, "'{{' starts a template placeholder, not YAML: fill the template first, or quote it.")
    y.error("Invalid mapping key starting with '" & y.ch & "'.")
  of ',', ']', '}':
    y.error("A key can't start with '" & y.ch & "': quote it.")
  else:
    if y.isDash:
      y.error("Expected a mapping key, found a sequence entry.")
    quoted = false
    result = y.parsePlainLine
  if quoted and '\n' in y.data[y.tok ..< y.idx]:
    y.errorTok("A mapping key must be on one line.")
  discard y.eatSpace
  # (after a quoted key the ':' needs no space in flow style, as in JSON)
  if not y.hasChar or y.ch != ':' or not (quoted and y.flow > 0) and
      not (y.peek(1) in {' ', '\t', '\n', '\r', '\0'} or y.flow > 0 and y.peek(1) in flowIndicators):
    y.errorTok((if y.hasChar and y.ch == ':': "Expected a space after the ':' of key '"
      else: "Expected ':' after mapping key '") & result & "'.")
  if not quoted and result.len == 0:
    y.errorTok("Empty keys are not supported.")
  if not quoted and result == "<<":
    y.errorTok("Merge keys (<<) are not supported.")
  inc y

proc isMappingStart*(y: var YamlParseContext): bool =
  ## to be called after eatSpaceAndComments,
  ## true if current position is the start of a key followed by `:`
  if y.ch in {'&', '*', '!', '%', '@', '`'}:
    return false # not a key: the value's parser says why
  let save = y.idx
  attempt:
    case y.ch
    of '"': discard y.parseDoubleQuoted
    of '\'': discard y.parseSingleQuoted
    else: discard y.parsePlainLine
    discard y.eatSpace
    result = y.hasChar and y.ch == ':' and
      (y.peek(1) in {' ', '\t', '\n', '\r', '\0'} or y.flow > 0 and y.peek(1) in flowIndicators or
        y.flow > 0 and y.data[save] in {'"', '\''})
  do:
    result = false
    y.issue = YamlIssue()
  y.idx = save

proc foundText*(y: YamlParseContext): string =
  ## what is at the current position, up to the end of the line (for error messages)
  result = ""
  var i = y.idx
  while i < y.data.len and y.data[i] notin {'\n', '\r'} and result.len < 30:
    result.add y.data[i]
    inc i
  while result.len > 0 and result[result.len - 1] == ' ':
    result.setLen(result.len - 1)

type SeenKeys = object
  ## the keys of a mapping so far, with their offsets: a list while it is small (most mappings),
  ## a table once it is big, so a mapping of many keys is not quadratic
  keys: seq[tuple[key: string, at: int]]
  table: Table[string, int]

proc checkKey(y: var YamlParseContext, seen: var SeenKeys, key: string) =
  ## a key can appear only once in a mapping (to be called right after parseKey)
  var first = -1
  if seen.keys.len < 16:
    for k in seen.keys:
      if k.key == key:
        first = k.at
    seen.keys.add (key, y.tok)
    if seen.keys.len == 16 and first < 0:
      for k in seen.keys:
        seen.table[k.key] = k.at
  elif key in seen.table:
    first = seen.table.getOrDefault(key)
  else:
    seen.table[key] = y.tok
  if first >= 0:
    y.errorTok("Duplicate key '" & key & "' (first at line " & $issueAt(y.data, first, "").line & ").")

const maxDepth* = 200
  ## how deep collections can nest: deeper is an error, not a stack overflow (nor Nim's limit
  ## of 2000 calls in debug builds: a level can take up to 5 or 6)

template inPath(y: var YamlParseContext, step: string, body: untyped) =
  ## runs body with `step` (a key or `[i]`) added to the path
  if y.path.len >= maxDepth:
    y.error("Collections nested deeper than " & $maxDepth & " levels.")
  y.path.add step
  body
  y.path.setLen(y.path.len - 1)

template withOwner(y: var YamlParseContext, newInd: int, newOwner: YamlOwner, body: untyped) =
  let
    savedInd = y.ind
    savedOwner = y.owner
  y.ind = newInd
  y.owner = newOwner
  body
  y.ind = savedInd
  y.owner = savedOwner

proc notAKey(y: var YamlParseContext, start: int) =
  ## after a flow collection: it can't be a mapping key (yammy's keys are scalars)
  var j = y.idx
  while j < y.data.len and y.data[j] == ' ':
    inc j
  if j < y.data.len and y.data[j] == ':' and (j + 1 == y.data.len or
      y.data[j + 1] in {' ', '\t', '\n', '\r'} or y.flow > 0 and y.data[j + 1] in flowIndicators):
    y.errorAt(start, "A flow collection can't be a mapping key: keys are scalars.")

proc flowSpace(y: var YamlParseContext) =
  ## skips space and comments inside a flow collection: its lines must be indented more
  ## than the owner of the collection
  discard y.eatSpaceAndComments
  if y.hasChar and y.atLineStart and y.col <= y.ind:
    y.error("Bad indentation in a flow collection: indent its lines more than its key or dash.")

template parseFlowSeqImpl*(y: var YamlParseContext, body: untyped) =
  ## parses a flow sequence `[a, b, c]`, body is run for every entry
  let start = y.idx
  inc y
  inc y.flow
  var n = 0
  while true:
    y.flowSpace
    if not y.hasChar:
      y.error("Unterminated flow sequence.")
    if y.ch == ']':
      inc y
      break
    if y.ch == ',':
      y.error("Expected a value before ','.")
    y.inPath("[" & $n & "]"):
      body
    inc n
    y.flowSpace
    if not y.hasChar:
      y.error("Unterminated flow sequence.")
    if y.ch == ',':
      inc y
    elif y.ch == ']':
      inc y
      break
    elif y.ch == ':':
      y.error("A mapping inside a flow sequence needs braces: [{a: 1}], not [a: 1].")
    else:
      y.error("Expected ',' or ']' in flow sequence.")
  dec y.flow
  y.notAKey(start)

template parseFlowMapImpl*(y: var YamlParseContext, key: untyped, body: untyped) =
  ## parses a flow mapping `{a: 1, b: 2}`, body is run for every entry
  ## with `key` (string) defined
  let start = y.idx
  inc y
  inc y.flow
  var seen = SeenKeys()
  while true:
    y.flowSpace
    if not y.hasChar:
      y.error("Unterminated flow mapping.")
    if y.ch == '}':
      inc y
      break
    if y.ch == ',':
      y.error("Expected a key before ','.")
    let key = y.parseKey
    y.checkKey(seen, key)
    y.inPath(key):
      body
    y.flowSpace
    if not y.hasChar:
      y.error("Unterminated flow mapping.")
    if y.ch == ',':
      inc y
    elif y.ch == '}':
      inc y
      break
    else:
      y.error("Expected ',' or '}' in flow mapping.")
  dec y.flow
  y.notAKey(start)

template parseSeqImpl*(y: var YamlParseContext, body: untyped) =
  ## parses a (block or flow) sequence, body is run for every entry
  ## and must parse it. null or an empty value is an empty sequence.
  discard y.eatSpaceAndComments
  if y.skipNull:
    discard
  elif y.ch == '[':
    y.parseFlowSeqImpl(body)
  else:
    if not y.isDash:
      y.error("Expected a sequence, found '" & y.foundText & "'.")
    if y.flow > 0:
      y.error("Block sequences are not allowed inside flow collections.")
    if not y.atLineStart and y.owner == ownerKey:
      y.error("A block sequence cannot start on the same line as its key.")
    let c = y.col
    var n = 0
    while true:
      inc y
      y.withOwner(c, ownerDash):
        y.inPath("[" & $n & "]"):
          body
      inc n
      discard y.eatSpaceAndComments
      if not y.hasChar or y.isDocMarker:
        break
      if not y.atLineStart:
        y.error("Unexpected content after sequence entry.")
      if y.col == c and y.isDash:
        continue
      if y.col > c:
        y.error("Bad indentation of sequence entry.")
      break

template parseMapImpl*(y: var YamlParseContext, key: untyped, body: untyped) =
  ## parses a (block or flow) mapping, body is run for every entry
  ## with `key` (string) defined and must parse its value.
  ## null or an empty value is an empty mapping.
  discard y.eatSpaceAndComments
  if y.skipNull:
    discard
  elif y.ch == '{':
    y.parseFlowMapImpl(key, body)
  else:
    if y.flow > 0:
      y.error("Block mappings are not allowed inside flow collections.")
    if not y.atLineStart and y.owner == ownerKey:
      y.error("A block mapping cannot start on the same line as its key.")
    if not y.atLineStart and y.owner == ownerTop:
      y.error("A block mapping cannot start on the '---' line.")
    let c = y.col
    var seen = SeenKeys()
    while true:
      let key = y.parseKey
      y.checkKey(seen, key)
      y.withOwner(c, ownerKey):
        y.inPath(key):
          body
      discard y.eatSpaceAndComments
      if not y.hasChar or y.isDocMarker:
        break
      if not y.atLineStart:
        y.error("Unexpected content after mapping value.")
      if y.col == c and not y.isDash:
        continue
      if y.col > c:
        y.error("Bad indentation of mapping key.")
      break

proc editDistance(a, b: string): int =
  ## Levenshtein distance, for "did you mean"
  var
    prev = newSeq[int](b.len + 1)
    cur = newSeq[int](b.len + 1)
  for j in 0 .. b.len:
    prev[j] = j
  for i in 1 .. a.len:
    cur[0] = i
    for j in 1 .. b.len:
      let cost = if a[i - 1] == b[j - 1]: 0 else: 1
      cur[j] = min(min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost)
    for j in 0 .. b.len:
      prev[j] = cur[j]
  prev[b.len]

proc unknownKey*(y: var YamlParseContext, key: string, names: seq[string]) =
  ## raises the error for an unknown key in strict mode, suggesting the closest field
  let k = toLowerAscii(key.replace("_", "").replace("-", ""))
  var
    best = ""
    bestDist = max(2, k.len div 3) + 1
  for n in names:
    let
      m = toLowerAscii(n.replace("_", ""))
      d = if k.len >= 3 and (m.startsWith(k) or k.startsWith(m)): 1 else: editDistance(k, m)
    if d < bestDist:
      best = n
      bestDist = d
  if best.len > 0:
    y.errorTok("Unknown key '" & key & "'. Did you mean '" & best & "'?")
  elif names.len > 0:
    y.errorTok("Unknown key '" & key & "'. Expected one of: " & names.join(", ") & ".")
  else:
    y.errorTok("Unknown key '" & key & "'.")

proc parseHook*[T](y: var YamlParseContext, v: var seq[T])
proc parseHook*[I, T](y: var YamlParseContext, v: var array[I, T])
proc parseHook*[T](y: var YamlParseContext, v: var set[T])
proc parseHook*[T: object](y: var YamlParseContext, v: var T)
proc parseHook*[T](y: var YamlParseContext, v: var ref T)
when defined(nimony): # (Nimony's HashSet wants `T: Keyable`)
  proc parseHook*[T: Keyable](y: var YamlParseContext, v: var HashSet[T])
else:
  proc parseHook*[T](y: var YamlParseContext, v: var HashSet[T])
proc parseHook*[K, V](y: var YamlParseContext, v: var Table[K, V])
proc parseHook*[K, V](y: var YamlParseContext, v: var OrderedTable[K, V])
proc parseHook*[T: tuple](y: var YamlParseContext, v: var T)
when not defined(nimony):
  proc parseHook*[T](y: var YamlParseContext, v: var OrderedSet[T])
  proc parseHook*(y: var YamlParseContext, v: var JsonNode)

proc skipValue*(y: var YamlParseContext) =
  ## skips any value (an unknown key's), checking that it is valid yaml
  when defined(nimony):
    discard y.eatSpaceAndComments
    if y.skipNull:
      discard
    elif y.ch == '[':
      y.parseFlowSeqImpl:
        y.skipValue
    elif y.ch == '{':
      y.parseFlowMapImpl(key):
        y.skipValue
    elif y.isDash:
      y.parseSeqImpl:
        y.skipValue
    elif y.flow == 0 and y.isMappingStart:
      y.parseMapImpl(key):
        y.skipValue
    else:
      var s = ""
      y.parseHook(s)
  else:
    var n: JsonNode
    y.parseHook(n)

proc parseHook*[T](y: var YamlParseContext, v: var seq[T]) =
  ## parses a sequence
  v.setLen 0
  y.parseSeqImpl:
    var e = default(T)
    y.parseHook(e)
    v.add e

proc parseHook*[I, T](y: var YamlParseContext, v: var array[I, T]) =
  ## parses an array, missing entries keep their default value
  var n = 0
  y.parseSeqImpl:
    if n >= v.len:
      y.error("Too many entries for array of length " & $v.len & ".")
    y.parseHook(v[typeof(low(v))(ord(low(v)) + n)])
    inc n

proc parseHook*[T](y: var YamlParseContext, v: var set[T]) =
  ## parses a set from a sequence
  v = {}
  y.parseSeqImpl:
    var e = default(T)
    y.parseHook(e)
    v.incl e

template parseSetImpl(y: var YamlParseContext, v, T: untyped) =
  v.clear
  y.parseSeqImpl:
    var e = default(T)
    y.parseHook(e)
    v.incl e

when defined(nimony):
  proc parseHook*[T: Keyable](y: var YamlParseContext, v: var HashSet[T]) =
    ## parses a hash set from a sequence
    y.parseSetImpl(v, T)
else:
  proc parseHook*[T](y: var YamlParseContext, v: var HashSet[T]) =
    ## parses a hash set from a sequence
    y.parseSetImpl(v, T)

when not defined(nimony):
  # Nimony's std/sets has no OrderedSet yet
  proc parseHook*[T](y: var YamlParseContext, v: var OrderedSet[T]) =
    ## parses an ordered set from a sequence
    y.parseSetImpl(v, T)

proc parseKeyAs[K](y: var YamlParseContext, s: string, k: var K) =
  ## parses a mapping key (already parsed as string `s`) into the key type of a table.
  ## `raw`: the text of the key is the scalar, it is not parsed as yaml again
  when K is string:
    k = s
  else:
    var
      ky = YamlParseContext(data: s, idx: 0, ind: -1, owner: ownerTop, raw: true)
      failed = false
    when defined(nimony):
      try:
        ky.parseHook(k)
      except:
        failed = true
    else:
      try:
        ky.parseHook(k)
      except YamlError:
        failed = true
    if failed:
      y.errorTok("Invalid key '" & s & "': " & ky.issue.msg)

template parseTableImpl(y: var YamlParseContext, v, K, V: untyped) =
  v.clear
  y.parseMapImpl(key):
    var
      k = default(K)
      e = default(V)
    y.parseKeyAs(key, k)
    if k in v:
      y.errorTok("Duplicate key '" & key & "'.")
    y.parseHook(e)
    v[k] = e

proc parseHook*[K, V](y: var YamlParseContext, v: var Table[K, V]) =
  ## parses a table from a mapping
  y.parseTableImpl(v, K, V)

proc parseHook*[K, V](y: var YamlParseContext, v: var OrderedTable[K, V]) =
  ## parses an ordered table from a mapping (keeps the order of the keys)
  y.parseTableImpl(v, K, V)

template isField(name: string, disc: static string): bool =
  ## true for every field but the discriminator `disc` of an object variant
  when defined(nimony): true # (Nimony: `name` isn't a constant; no variants there anyway)
  else: name != disc

when not defined(nimony):
  # object variants: Nimony's macros can't read a type yet (no getTypeImpl)
  # (procs of their own, not nested: a closure can't be `inline`, as release builds push)
  proc addCases(n: NimNode, cases: var seq[NimNode]) {.compileTime.} =
    if n.kind == nnkRecCase: cases.add n
    if n.kind in {nnkRecList, nnkRecCase, nnkOfBranch, nnkElse}:
      for c in n: addCases(c, cases)

  proc addFieldNames(n: NimNode, names: var seq[string]) {.compileTime.} =
    if n.kind == nnkIdentDefs:
      for i in 0 ..< n.len - 2: names.add $n[i]
    elif n.kind in {nnkRecList, nnkOfBranch, nnkElse}:
      for c in n: addFieldNames(c, names)

  proc variantParts(T: NimNode): seq[NimNode] {.compileTime.} =
    ## the `case` parts of an object type, also the nested ones
    let impl = T.getTypeInst[1].getTypeImpl
    if impl.kind == nnkObjectTy:
      addCases(impl[2], result)

  macro discriminatorName(T: typedesc): string =
    ## name of discriminator field of an object variant ("" if not a variant)
    let parts = variantParts(T)
    if parts.len > 1:
      error("yammy: an object with more than one `case` is not supported (" & T.getTypeInst[1].repr &
        "). Write a parseHook for it, or move a `case` to its own object.")
    if parts.len == 0:
      return newLit("")
    let n = parts[0][0]
    newLit($(if n.kind == nnkIdentDefs: n[0] else: n))

  macro branchFieldNames(T: typedesc): seq[string] =
    ## the names of the fields in the branches of an object variant
    var names: seq[string]
    for part in variantParts(T):
      for i in 1 ..< part.len: addFieldNames(part[i], names)
    newLit(names)

  macro discriminatorField(v: typed, name: static string): untyped =
    newDotExpr(v, ident(name))

  macro newVariant(v: typed, name: static string, value: typed): untyped =
    ## v = T(name: value)
    newAssignment(v, nnkObjConstr.newTree(getTypeInst(v),
      nnkExprColonExpr.newTree(ident(name), value)))

type FieldsDone = object
  ## the keys of an object so far: the fields they set, and the ones that match no field
  fields, skipped: seq[tuple[name: string, at: int]]

func has(done: FieldsDone, name: string): bool =
  result = false
  for f in done.fields:
    if f.name == name:
      return true

proc fieldNames[T](v: T): seq[string] =
  ## the names of the fields of `v` (of an object variant: with those of its current branch)
  result = @[]
  for name, e in v.fieldPairs:
    result.add name

proc checkBranch(y: var YamlParseContext, done: FieldsDone, key: string, before, names: seq[string]) =
  ## after the discriminator `key` of an object variant changed its fields from `before` to
  ## `names`: no key before it can be for a field of a branch (its value would be lost)
  var
    early = ""
    at = -1
  for f in done.fields:
    if f.name notin names:
      early = f.name
      at = f.at
      break
  if at < 0:
    for s in done.skipped:
      for name in names:
        if at < 0 and name notin before and fieldMatches(name, s.name):
          early = s.name
          at = s.at
  if at >= 0:
    if y.path.len > 0:
      y.path[y.path.len - 1] = early
    y.errorAt(at, "Key '" & early & "' comes before '" & key & "', which decides if it is a field: put '" &
      key & "' first.")

proc parseFields[T](y: var YamlParseContext, v: var T, key: string,
    done: var FieldsDone, disc: static string = "") =
  ## parses value for field with name matching key (or skips it, or in strict mode raises)
  var
    k = key
    found = false
  let at = y.tok
  when compiles(renameHook(v, k)):
    renameHook(v, k)
  when defined(nimony):
    let before = fieldNames(v)
  for name, e in v.fieldPairs:
    when isField(name, disc):
      if not found and fieldMatches(name, k):
        found = true
        if done.has(name):
          y.errorTok("Key '" & key & "' sets field '" & name & "' again.")
        done.fields.add (name, at)
        y.parseHook(e)
  when defined(nimony):
    if found:
      # assigning the discriminator of an object variant changes its fields, but not their bytes:
      # clear them before anything reads (or destroys) an int as a string
      let names = fieldNames(v)
      if names != before:
        for name, e in v.fieldPairs:
          if name notin before:
            `=wasMoved`(e)
            e = default(typeof(e))
        y.checkBranch(done, key, before, names)
  if not found:
    if y.strict:
      var names = fieldNames(v) # (the discriminator too: it is a valid key)
      when not defined(nimony): # (Nimony doesn't know which field is the discriminator)
        when disc != "":
          if not done.has(disc):
            for name in branchFieldNames(T):
              if fieldMatches(name, k):
                y.errorTok("Key '" & key & "' is not a field of the default branch: put '" & disc & "' first.")
      y.unknownKey(key, names)
    done.skipped.add (k, at)
    y.skipValue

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

proc parseHook*[T: tuple](y: var YamlParseContext, v: var T) =
  ## parses a named tuple from a mapping and an unnamed tuple from a sequence
  if v.isNamed:
    var done = FieldsDone()
    y.parseMapImpl(key):
      y.parseFields(v, key, done)
  else:
    var n = 0
    y.parseSeqImpl:
      var
        i = 0
        found = false
      for name, e in fieldPairs(v):
        if i == n:
          found = true
          y.parseHook(e)
        inc i
      if not found:
        y.error("Too many entries for tuple of length " & $i & ".")
      inc n

when not defined(nimony):
  template parseVariantImpl(y: var YamlParseContext, v: typed, disc: static string,
      done: var FieldsDone) =
    ## an object variant: the discriminator key makes a new object of its branch
    y.parseMapImpl(key):
      var k = key
      when compiles(renameHook(v, k)):
        renameHook(v, k)
      if fieldMatches(disc, k):
        if done.has(disc):
          y.errorTok("Key '" & key & "' sets field '" & disc & "' again.")
        done.fields.add (disc, y.tok)
        let before = fieldNames(v)
        var d: typeof(v.discriminatorField(disc))
        y.parseHook(d)
        let old = v
        v.newVariant(disc, d)
        when compiles(newHook(v)):
          newHook(v)
          v.newVariant(disc, d)
        y.checkBranch(done, key, before, fieldNames(v))
        # keep fields parsed before the discriminator
        for n1, e1 in v.fieldPairs:
          for n2, e2 in old.fieldPairs:
            when n1 == n2 and n1 != disc:
              e1 = e2
      else:
        y.parseFields(v, key, done, disc)

proc parseHook*[T: object](y: var YamlParseContext, v: var T) =
  ## parses an object from a mapping.
  ## unknown keys are skipped (an error in strict mode), missing keys keep their default value.
  ## hooks used (if defined): `newHook(v)`, `renameHook(v, key)`, `postHook(v)`
  ## for object variants the discriminator must come before the fields of its branches
  when compiles(newHook(v)):
    newHook(v)
  var done = FieldsDone()
  discard y.eatSpaceAndComments
  let start = y.idx
  when defined(nimony):
    y.parseMapImpl(key):
      y.parseFields(v, key, done)
  else:
    const disc = discriminatorName(T)
    when disc == "":
      y.parseMapImpl(key):
        y.parseFields(v, key, done)
    else:
      y.parseVariantImpl(v, disc, done)
  y.tok = start # an error of the hook is about the whole object
  when compiles(postHook(v)):
    postHook(v)

proc parseHook*[T](y: var YamlParseContext, v: var ref T) =
  ## parses a ref, null gives nil
  discard y.eatSpaceAndComments
  if y.skipNull:
    v = nil
  else:
    new(v)
    y.parseHook(v[])

type PlainKind* = enum
  ## what a plain scalar is in the yaml 1.2 core schema (for untyped values)
  plainNull, plainTrue, plainFalse, plainInt, plainFloat, plainString

proc plainKind*(s: string, i: var BiggestInt, f: var float): PlainKind =
  ## resolves the type of a plain scalar according to yaml 1.2 core schema
  ## (so `no` or `1.10.2` are strings). `i` or `f` get the value of a number.
  case s
  of "", "null", "Null", "NULL", "~":
    return plainNull
  of "true", "True", "TRUE":
    return plainTrue
  of "false", "False", "FALSE":
    return plainFalse
  of ".inf", ".Inf", ".INF", "+.inf", "+.Inf", "+.INF":
    f = Inf
    return plainFloat
  of "-.inf", "-.Inf", "-.INF":
    f = NegInf
    return plainFloat
  of ".nan", ".NaN", ".NAN":
    f = NaN
    return plainFloat
  else:
    discard
  if s[0] in Digits or s[0] in {'+', '-', '.'}:
    var
      neg = false
      mag: BiggestUInt = 0
    # the core schema has only lowercase 0x and 0o, without a sign, and no 0b
    let prefixed = s.len > 2 and s[0] == '0' and s[1] in {'x', 'o'}
    var decimal = true
    for j, c in s:
      if c notin Digits and (j > 0 or c notin {'+', '-'}):
        decimal = false
    if (prefixed or decimal) and '_' notin s and parseIntLit(s, neg, mag):
      if mag <= BiggestUInt(high(BiggestInt)):
        i = if neg: -BiggestInt(mag) else: BiggestInt(mag)
        return plainInt
      if neg and mag == BiggestUInt(high(BiggestInt)) + 1:
        i = low(BiggestInt)
        return plainInt
      if prefixed: # as a float, like a decimal that is too big
        f = float(mag)
        return plainFloat
    if isFloatLit(s):
      f = parseFloat(s)
      return plainFloat
  plainString

when defined(nimony):
  # Nimony's std/json is a NIF tree built by its parser: yammy writes JSON text for it
  proc addJsonString(o: var string, s: string) =
    o.add '"'
    escapeJsonUnquoted(s, o)
    o.add '"'

  proc addJson(y: var YamlParseContext, o: var string) =
    ## the value at the current position as JSON text
    discard y.eatSpaceAndComments
    if y.atValueEnd:
      o.add "null"
      return
    template jsonSeq =
      o.add '['
      var first = true
      y.parseSeqImpl:
        if not first: o.add ','
        first = false
        y.addJson(o)
      o.add ']'
    template jsonMap =
      o.add '{'
      var first = true
      y.parseMapImpl(key):
        if not first: o.add ','
        first = false
        o.addJsonString(key)
        o.add ':'
        y.addJson(o)
      o.add '}'
    template jsonString =
      var s = ""
      y.parseHook(s)
      o.addJsonString(s)
    if y.ch == '[': jsonSeq
    elif y.ch == '{': jsonMap
    elif y.ch in {'|', '>'}: jsonString
    elif y.isDash: jsonSeq
    elif y.flow == 0 and y.isMappingStart: jsonMap
    elif y.ch in {'"', '\''}: jsonString
    else:
      var
        s = ""
        i: BiggestInt = 0
        f = 0.0
      y.parseHook(s)
      case plainKind(s, i, f)
      of plainNull: o.add "null"
      of plainTrue: o.add "true"
      of plainFalse: o.add "false"
      of plainInt: o.add $i
      of plainFloat:
        if f != f or f == Inf or f == NegInf:
          y.errorTok("JSON has no " & s & ": use a float field.") # (and Nimony's JsonTree is JSON)
        o.add $f
      of plainString: o.addJsonString(s)

  proc parseHook*(y: var YamlParseContext, v: var JsonTree) =
    ## parses any value into a JsonTree (Nimony's JSON).
    ## types of plain scalars are resolved according to yaml 1.2 core schema
    ## (so `no` or `1.10.2` are strings)
    var o = ""
    y.addJson(o)
    v = parseJson(o)
else:
  proc resolvePlain*(s: string): JsonNode =
    ## resolves the type of a plain scalar according to yaml 1.2 core schema
    var
      i: BiggestInt = 0
      f = 0.0
    case plainKind(s, i, f)
    of plainNull: newJNull()
    of plainTrue: newJBool(true)
    of plainFalse: newJBool(false)
    of plainInt: newJInt(i)
    of plainFloat: newJFloat(f)
    of plainString: newJString(s)

  proc parseHook*(y: var YamlParseContext, v: var JsonNode) =
    ## parses any value into a JsonNode.
    ## types of plain scalars are resolved according to yaml 1.2 core schema
    ## (so `no` or `1.10.2` are strings)
    discard y.eatSpaceAndComments
    if y.atValueEnd:
      v = newJNull()
      return
    case y.ch
    of '[':
      v = newJArray()
      y.parseSeqImpl:
        var e: JsonNode
        y.parseHook(e)
        v.add e
    of '{':
      v = newJObject()
      y.parseMapImpl(key):
        var e: JsonNode
        y.parseHook(e)
        v[key] = e
    of '|', '>':
      var s = ""
      y.parseHook(s)
      v = newJString(s)
    else:
      if y.isDash:
        v = newJArray()
        y.parseSeqImpl:
          var e: JsonNode
          y.parseHook(e)
          v.add e
      elif y.flow == 0 and y.isMappingStart:
        v = newJObject()
        y.parseMapImpl(key):
          var e: JsonNode
          y.parseHook(e)
          v[key] = e
      elif y.ch in {'"', '\''}:
        var s = ""
        y.parseHook(s)
        v = newJString(s)
      else:
        var s = ""
        y.parseHook(s)
        v = resolvePlain(s)

proc checkChars(y: var YamlParseContext, start: int) =
  ## the text parsed (from `start` to here) must be UTF-8, without control characters
  ## (except tabs and line breaks): they are not valid in yaml, an escape like `"\\x01"` is
  var i = start
  let stop = min(y.idx, y.data.len)
  while i < stop:
    let c = ord(y.data[i])
    if c >= 0x20 and c < 0x7F or c == 9 or c == 10 or c == 13:
      inc i
      continue
    if c < 0x80:
      y.errorAt(i, "Invalid control character: in a double quoted string, write it as \\x" & toHex(c, 2) & ".")
    let n = if c in 0xC2..0xDF: 1 elif c in 0xE0..0xEF: 2 elif c in 0xF0..0xF4: 3 else: 0
    var
      ok = n > 0 and i + n < y.data.len
      code = if n == 1: c and 0x1F elif n == 2: c and 0x0F else: c and 0x07
    if ok:
      for j in 1 .. n:
        let d = ord(y.data[i + j])
        if (d and 0xC0) != 0x80: ok = false
        code = code * 64 + (d and 0x3F)
      if n == 2 and (code < 0x800 or code >= 0xD800 and code <= 0xDFFF) or
          n == 3 and (code < 0x10000 or code > 0x10FFFF):
        ok = false
    if not ok:
      y.errorAt(i, "Invalid UTF-8.")
    if code >= 0x80 and code < 0xA0 and code != 0x85:
      y.errorAt(i, "Invalid control character: in a double quoted string, write it as \\x" & toHex(code, 2) & ".")
    inc i, n + 1

proc skipEndMarker(y: var YamlParseContext) =
  ## skips a document end marker `...` and its line, which can only hold a comment
  inc y.idx, 3
  discard y.eatSpace
  if y.hasChar and y.ch notin {'#', '\t', '\n', '\r'}:
    y.error("Unexpected content after the document end marker '...'.")
  discard y.eatSpaceAndComments

proc fromYaml*[T](y: var YamlParseContext, x: typedesc[T]): T =
  ## parses a whole document from the context
  result = default(T)
  let start = y.idx
  discard y.eatSpaceAndComments
  if y.isDocMarker and y.data.continuesWith("---", y.idx):
    inc y.idx, 3
  y.parseHook(result)
  discard y.eatSpaceAndComments
  if y.hasChar and y.isDocMarker and y.data.continuesWith("...", y.idx):
    y.skipEndMarker
  if y.hasChar:
    if y.isDocMarker:
      y.error("A second document: use fromYamlDocs (or yamlDocs) to read several.")
    y.error("Unexpected content after value.")
  y.checkChars(start)

proc fromYaml*[T](s: string, x: typedesc[T], strict = false): T =
  ## Takes yaml and outputs the object it represents.
  ## * Unknown keys are skipped, or with `strict = true` they are an error.
  ## * Missing keys keep their default values.
  ## * A key twice in the same mapping is always an error.
  ## * `proc newHook(foo: var ...)` Can be used to populate default values.
  ## Nim raises a `YamlError` (its `issue` has line, column, path and snippet); Nimony raises
  ## `ValueError` (use the overload with `err`, or `validate`, to get the issue).
  var y = newYamlParseContext(s, strict)
  y.fromYaml(T)

proc fromFrontMatter*[T](y: var YamlParseContext, x: typedesc[T]): T =
  ## parses the front matter at the start of the context's data (a Markdown file, say):
  ## the yaml between a first line `---` and the next line `---` (or `...`).
  ## Leaves `y.idx` at the start of the body. No front matter parses like an empty document.
  result = default(T)
  let start = frontMatterStart(y.data)
  if start < 0:
    var empty = newYamlParseContext("", y.strict)
    result = empty.fromYaml(T)
    y.idx = 0
    return
  y.idx = start
  y.parseHook(result)
  discard y.eatSpaceAndComments
  if not y.hasChar:
    y.errorAt(bomLen(y.data), "Front matter not closed: no line '---' after this one.")
  if not y.isDocMarker:
    y.error("Unexpected content after value.")
  y.checkChars(start)
  y.idx = afterLine(y.data, y.idx)

proc fromFrontMatter*[T](s: string, x: typedesc[T], strict = false): T =
  ## parses the front matter of `s` (yaml between a first line `---` and the next `---`)
  ## into a `T`, and ignores the rest. Errors report lines and columns of `s` itself.
  var y = newYamlParseContext(s, strict)
  y.fromFrontMatter(T)

proc splitFrontMatter*[T](s: string, x: typedesc[T], strict = false): tuple[meta: T, body: string] =
  ## parses the front matter of `s` into a `T` and returns it with the body, what follows it:
  ## `let (post, body) = md.splitFrontMatter(Post)`. No front matter: the default value and all of `s`.
  var y = newYamlParseContext(s, strict)
  let meta = y.fromFrontMatter(T)
  result = (meta: meta, body: s[y.idx ..< s.len])

proc nextDoc*[T](y: var YamlParseContext, v: var T): bool =
  ## parses the next document of a stream (several documents separated by `---`) into `v`.
  ## Empty documents are skipped. Returns false when there are no more documents.
  let start = y.idx
  while true:
    discard y.eatSpaceAndComments
    if not y.hasChar:
      y.checkChars(start)
      return false
    if y.isDocMarker:
      if y.data.continuesWith("...", y.idx): # an end marker with no document before it
        y.skipEndMarker
        continue
      inc y.idx, 3
      discard y.eatSpaceAndComments
      if not y.hasChar:
        y.checkChars(start)
        return false
      if y.isDocMarker: # `---` right after `---`: an empty document
        continue
    y.ind = -1
    y.owner = ownerTop
    y.flow = 0
    y.path.setLen 0
    v = default(T)
    y.parseHook(v)
    discard y.eatSpaceAndComments
    if y.hasChar and y.isDocMarker and y.data.continuesWith("...", y.idx):
      y.skipEndMarker # after an end marker a document may start without `---`
    elif y.hasChar and not y.isDocMarker:
      y.error("Unexpected content after value.")
    y.checkChars(start)
    return true

iterator yamlDocs*[T](s: string, x: typedesc[T], strict = false): T {.sideEffect.} =
  ## the documents of a yaml stream (separated by `---`, optionally ended by `...`), one at a
  ## time, each parsed into a `T`. Empty documents are skipped.
  var
    y = newYamlParseContext(s, strict)
    v = default(T)
  while y.nextDoc(v):
    yield v

proc fromYamlDocs*[T](s: string, x: typedesc[T], strict = false): seq[T] =
  ## every document of a yaml stream (separated by `---`), each parsed into a `T`.
  ## Empty documents are skipped; errors give lines and columns of the whole stream.
  result = @[]
  var
    y = newYamlParseContext(s, strict)
    v = default(T)
  while y.nextDoc(v):
    result.add v

when defined(release):
  {.pop.}
when defined(nimony):
  {.pop.}

template catching(y: var YamlParseContext, err: var YamlIssue, body: untyped) =
  ## runs body; an error goes to `err` instead of raising
  err = YamlIssue()
  when defined(nimony):
    try:
      body
    except:
      err = y.issue
      if err.msg.len == 0: # a hook's own error: Nimony has only its code
        err = issueAt(y.data, y.tok, "Invalid value (from a hook).", pathString(y.path))
  else:
    try:
      body
    except YamlError as e:
      err = e.issue
    except CatchableError as e: # a hook's own error
      err = issueAt(y.data, y.tok, e.msg, pathString(y.path))

proc fromYaml*[T](s: string, x: typedesc[T], err: var YamlIssue, strict = false): T =
  ## Like `fromYaml(s, T)`, but never raises: on error `err` gets the issue
  ## (and the result is the default value), on success `err.msg` is "". Same on Nim and Nimony.
  var y = newYamlParseContext(s, strict)
  result = default(T)
  y.catching(err):
    result = y.fromYaml(T)
  if err.msg.len > 0:
    result = default(T)

proc fromYaml*[T](s: string, x: typedesc[T], err: var string, strict = false): T =
  ## Like `fromYaml(s, T, err: var YamlIssue)`, with the issue as text ("" if none)
  var issue = YamlIssue()
  result = fromYaml(s, T, issue, strict)
  err = $issue

proc splitFrontMatter*[T](s: string, x: typedesc[T], err: var YamlIssue,
    strict = false): tuple[meta: T, body: string] =
  ## Like `splitFrontMatter(s, T)`, but never raises: on error `err` gets the issue, and the
  ## result is the default value and an empty body.
  var y = newYamlParseContext(s, strict)
  result = (meta: default(T), body: "")
  y.catching(err):
    result.meta = y.fromFrontMatter(T)
  if err.msg.len > 0:
    result.meta = default(T)
  else:
    result.body = s[y.idx ..< s.len]

proc fromFrontMatter*[T](s: string, x: typedesc[T], err: var YamlIssue, strict = false): T =
  ## Like `fromFrontMatter(s, T)`, but never raises: on error `err` gets the issue.
  splitFrontMatter(s, T, err, strict).meta

proc fromYamlDocs*[T](s: string, x: typedesc[T], err: var YamlIssue, strict = false): seq[T] =
  ## Like `fromYamlDocs(s, T)`, but never raises: on error `err` gets the issue and the
  ## result is empty.
  var
    y = newYamlParseContext(s, strict)
    v = default(T)
  result = @[]
  y.catching(err):
    while y.nextDoc(v):
      result.add v
  if err.msg.len > 0:
    result = @[]

proc validate*[T](s: string, x: typedesc[T], strict = false): YamlIssue =
  ## Checks that `s` is a valid `T` in yaml. Returns the first issue, or one with
  ## `msg == ""` if there is none. Never raises: made for editors and web pages (JS backend).
  result = YamlIssue()
  discard fromYaml(s, T, result, strict)
