##[

## JS-NOTE:
- Deno path-opened files do not expose a numeric fd, so `fileno()` returns -1
- write to fd is achieved by using the fd directly,
  not a `dup`'ed copy, so `close()` on it also closes the original fd

## different from Python

### seek
There is difference that Python's `TextIOBase.seek`
will reset state of encoder at some conditions,
while Nim doesn't have access to encoder's state
Therefore, `seek` here doesn't change that

### iter over file
Python's `__next__` will yield newline as part of result
but Nim's `iterator lines` does not

]##

import std/[
  strutils, unicode,
]
import pkg/vsyncio as nio
import pkg/ncodecs
import pkg/pyerrors/oserr
import pkg/pystrbytes_decl

import ./[types, consts,]

export consts

converter toUnderFile(f: IOBase): nio.File = f.file

proc flush*(f: IOBase) =
  when defined(js):
    f.file.flushFile()
  else:
    proc c_fflush(f: syncio.File): cint {.cdecl,
      importc: "fflush", header: "<stdio.h>".}
    let ret = f.file.c_fflush()
    if ret != 0:
      raiseErrno()

func tell*(f: IOBase): int64 = f.getFilePos()

proc fileno*(f: IOBase): int = int getFileHandle f

template Raise(exc; msg): untyped =
  raise newException(exc, msg)

method seek*(f: IOBase, cookie: int64, whence=SEEK_SET): int64{.base, discardable.} =
  f.setFilePos(cookie, FileSeekPos(whence))
  result = f.getFilePos()
method seek*(self: TextIOWrapper, cookie: int64, whence=SEEK_SET): int64{.discardable.} =
  runnableExamples:
    var f = open("tempfiletest", 'w')
    doAssertRaises UnsupportedOperation:
      f.seek(1, SEEK_CUR)
    f.close()
  if self.closed:
    Raise ValueError, ("tell on closed file")
  var
    mwhence = whence
    mcookie = cookie
  case whence
  of SEEK_CUR:
    if cookie != 0:
      Raise UnsupportedOperation, ("can't do nonzero end-relative seeks")
    # Seeking to the current position should attempt to
    # sync the underlying buffer with the current position.
    mwhence = 0
    mcookie = self.tell()
  of SEEK_END:
    if cookie != 0:
      Raise UnsupportedOperation, ("can't do nonzero end-relative seeks")
    self.flush()
    return procCall seek(IOBase(self), 0, whence)
  else: discard
  if whence != SEEK_SET:
    Raise ValueError, ("unsupported whence ($#)" % $whence)
  # whence == SEEK_SET
  if cookie < 0:
    Raise ValueError, ("negative seek position '$#'" % $cookie)
  self.flush()

  # XXX: Python has accessment to its encoder state,
  # but not Nim, thus here is no state reset or relative behavior...
  # the following is Python's doc comment:

  # The strategy of seek() is to go back to the safe start point
  # and replay the effect of read(chars_to_skip) from there.
  return procCall seek(IOBase(self), 0, whence)

when not defined(js):
  proc c_fgetc(stream: syncio.File): cint {.
    importc: "fgetc", header: "<stdio.h>", tags: [].}
  proc c_ungetc(c: cint, f: syncio.File): cint {.
    importc: "ungetc", header: "<stdio.h>", tags: [].}

proc peekChar(self: IOBase): char =
  when defined(js):
    let c = self.file.readChar()
    self.file.pushCharBack(c)
    result = c
  else:
    let ci = c_fgetc(self.file)
    if ci < 0.cint: raise newException(EOFError, "")
    discard c_ungetc(ci, self.file)
    result = char ci

template Iencode =
  result = self.codec.decode(result)

const NoneChar = '\0'  # means None
type
  NL_t = array[2, char]
  sNL_t = static NL_t
template only1nl(c): untyped = [c, NoneChar]
const AllNL = [NoneChar, NoneChar]

proc add(s: var string, nl: NL_t) =
  if nl[0] == NoneChar: return
  s.add nl[0]
  if nl[1] != NoneChar:
    s.add nl[1]
  
# TODO: re-impl using `_get_decoded_chars` (like Python)
template t_readlineTill(res; cond: bool, till: sNL_t = only1nl('\n')): NL_t = 
  # a very slowish impl...
  var nlRes: NL_t
  try:
    while cond:
      nlRes[0] = self.readChar()
      when till == AllNL:
        if nlRes[0] == '\n':
          nlRes = only1nl '\n'
          break
        elif nlRes[0] == '\r':
          if self.peekChar() == '\n':
            nlRes[1] = self.readChar()
          else:
            nlRes[1] = NoneChar
          break
        else:
          res.add nlRes[0]
      
      else:
        if nlRes[0] == till[0]:
          when till[1] == NoneChar:
            nlRes[1] = NoneChar
            break
          else:
            if self.peekChar() == till[1]:
              nlRes[1] = self.readChar()
              break
            else:
              res.add nlRes[0]
        else:
          res.add nlRes[0]

  except EOFError:
    for e in nlRes.mitems:
      if e notin {'\r', '\n'}:
        e = NoneChar
  nlRes

proc readlineTill(self: IOBase, res: var string, cond: bool, till: sNL_t = only1nl('\n')): NL_t = 
  t_readlineTill res, cond, till

template readlineImpl(self: RawIOBase; cond): untyped{.dirty.} =
  ## The line terminator is always bytes '\n' for binary files
  var res: string
  res.add self.readlineTill(res, cond)
  res

{.pragma: EncodingIOEffects, raises: [IOError, ValueError, LookupError, OSError].}
{.pragma: rIOError, raises: [IOError].}
template notImpl = doAssert false, "not impl"

method readline*(self: IOBase; res: var string) {.EncodingIOEffects, base.} = notImpl
method readline*(self: IOBase, size: int; res: var string) {.EncodingIOEffects, base.} = notImpl

proc readline*(self: RawIOBase): PyBytes {.rIOError.} = bytes readlineImpl(self, true)
proc readline*(self: RawIOBase, size: Natural): PyBytes {.rIOError.} =
  bytes readlineImpl(self, res.len<size)

{.pragma: empty.}
template gen(RawIOBase; readline; pragmas: untyped = empty) {.dirty.} =
  method readline*(self: RawIOBase; res: var string){.pragmas.} = res = $self.readline()
  method readline*(self: RawIOBase, size: int; res: var string) {.pragmas.} = res = $self.readline size

template genRl(RawIOBase; pragmas: untyped = empty) {.dirty.} = gen(RawIOBase, readline, pragmas)
template genR (RawIOBase; pragmas: untyped = empty) {.dirty.} = gen(RawIOBase, read, pragmas)

genRl RawIOBase, rIOError


template readlineWithTill(Till) =
  template addTill(nl) = result.add Till(nl)
  case self.newline
  of nlUniversal:
    if Till(AllNL) != [NoneChar, NoneChar]:
      result.add '\n'
  of nlUniversalAsIs: addTill AllNL
  of nlCarriage: addTill only1nl '\r'
  of nlReturn: addTill only1nl '\n'
  of nlCarriageReturn: addTill ['\r', '\n']

proc readlineImpl(self: NoEncTextIOWrapper): string =
  template Till(nl): untyped = self.readlineTill(result, true, nl)
  readlineWithTill Till
  #[case self.newline: of nlUniversal:
    if self.file.readLine(result): if not self.file.endOfFile: result.add '\n']#
  # If coding as above, we have to check EOF, as the line above only returns false when reading at EOF
  # But we just cannot, as Python's `readline()` for `newline=None` even treat '\r' as newline,
  #  while Nim's readline (innerly calling `fgets` of C) doesn't
  
proc readlineImpl(self: NoEncTextIOWrapper, size: int): string =
  template Till(nl): untyped = t_readlineTill(result, result.len<size, nl)
  readlineWithTill Till

proc readline*(self: NoEncTextIOWrapper): PyStr {.raises: [IOError].} =
  str self.readlineImpl()
proc readline*(self: NoEncTextIOWrapper, size: int): PyStr =
  ## ..warning:: size is currently in bytes, not in characters
  # XXX: see above
  result = str self.readlineImpl(size)

genRl NoEncTextIOWrapper, EncodingIOEffects


proc readline*(self: TextIOWrapper): PyStr {.EncodingIOEffects.} =
  ## Python's readline
  runnableExamples:
    import std/strutils
    const fn = "tempfiletest"
    proc check(ls: varargs[string], newline: string) =
      var f = open(fn, newline=newline)
      for l in ls:
        let s = f.readline()
        assert s == l, 
          "expected $#, but got $#, with newline=$#" % [l.repr, s.repr, newline.repr]
        
      f.close()
    
    writeFile fn, "abc\r\n123\n-\r_"

    check "abc\n", "123\n", "-\n", "_", newline=DefNewLine
    check "abc\r\n", "123\n", "-\r", "_", newline=""
    check "abc\r", "\n123\n-\r", "_", newline="\r"
    check "abc\r\n", "123\n", "-\r_", newline="\n"
    check "abc\r\n", "123\n-\r_", newline="\r\n"
  result = self.readlineImpl()
  Iencode
proc readline*(self: TextIOWrapper, size: Natural): PyStr =
  result = self.readlineImpl(size)
  Iencode

genRl TextIOWrapper, EncodingIOEffects


method read*(self: IOBase; res: var string) {.EncodingIOEffects, base.} = notImpl
method read*(self: IOBase, size: int; res: var string) {.EncodingIOEffects, base.} = notImpl

proc read*(self: RawIOBase): PyBytes {.raises: [IOError].} = bytes self.file.readAll
proc readImpl(self: RawIOBase, size: int): string =
  when defined(js):
    for _ in 0..<size:
      try:
        result.add self.file.readChar()
      except EOFError:
        break
  else:
    result = newString(size)
    let n = self.file.readChars(toOpenArray(result, 0, size-1))
    result.setLen(n)
proc read*(self: RawIOBase, size: int): PyBytes = bytes self.readImpl(size) 

# TODO: re-impl using `_get_decoded_chars` (like Python)
proc readImpl(self: NoEncTextIOWrapper): string =
  while true:
    let s = self.readlineImpl()
    if s == "": break
    result.add s

proc read*(self: NoEncTextIOWrapper): PyStr {.raises: [IOError].} = str self.readImpl()
proc read*(self: TextIOWrapper): PyStr {.EncodingIOEffects.} =
  result = self.readImpl()
  Iencode

# XXX: very slowish
proc readImpl(self: NoEncTextIOWrapper, size: int): string = 
  var left = size
  while left > 0:
    let s = self.readline(left)
    left.dec s.len
    if s == "": break
    result.add s

proc read*(self: NoEncTextIOWrapper, size: int): PyStr =
  result = self.readImpl(size)

proc read*(self: TextIOWrapper, size: int): PyStr =
  result = self.readImpl(size)
  Iencode

genR RawIOBase, rIOError
genR NoEncTextIOWrapper, EncodingIOEffects
genR TextIOWrapper, EncodingIOEffects


proc writeAux(self: IOBase, s: string): int{.discardable, raises: [IOError].} =
  self.file.write s
  s.len

method write*(self: IOBase, s: string): int {.discardable, EncodingIOEffects, base.} =
  writeAux(self, s)

template genW(RawIOBase; body) {.dirty.} =
  method write*(self: RawIOBase, s: string): int {.discardable, EncodingIOEffects.} = body

proc write*(self: RawIOBase, s: openArray[char]): int{.discardable, raises: [IOError].} =
  var text = newString(s.len)
  for i, c in s:
    text[i] = c
  writeAux(IOBase(self), text)

proc write*(self: RawIOBase, s: PyBytes): int{.discardable, raises: [IOError].} =
  writeAux(IOBase(self), $s)

const UniversalNewLineForWrite =
  when defined(js): "\n"  # os.linesep of node/deno
  else: "\p"

proc writeImpl(self: NoEncTextIOWrapper, s: string, cvtRet: proc(s: string): int{.EncodingIOEffects.}): int{.discardable.} =
  proc retSubs(toNewLine: string): int = cvtRet(s.replace("\n", toNewLine))
  case self.newline
  of nlUniversalAsIs, nlReturn:
    # no translation takes place.
    cvtRet s
  of nlUniversal: retSubs UniversalNewLineForWrite
  of nlCarriage: retSubs "\r"
  of nlCarriageReturn: retSubs "\r\n"

proc write*(self: NoEncTextIOWrapper, s: PyStr): int{.discardable.} =
  proc cvtRet(oriStr: string): int =
    discard writeAux(IOBase(self), s)
    s.len
  writeImpl(self, s, cvtRet)

proc write*(self: TextIOWrapper, s: PyStr): int{.discardable, EncodingIOEffects.} =
  ## Writes the `s` to the stream and return the number of characters written
  ## 
  ## The following is from Python's doc of `open`: 
  ## if newline is None, any '\n' characters written are translated to
  ##  the system default line separator, os.linesep.
  ## If newline is "" or '\n', no translation takes place.
  ## If newline is any of the other legal values,
  ## any '\n' characters written are translated to the given string.
  runnableExamples:
    const fn = "tempfiletest"
    proc checkW(s, dest: string, newline=DefNewLine, encoding=DefEncoding;
        writeLen=dest.len  # dest.len returns bytes size
      ) =
      var f = open(fn, 'w', newline=newline, encoding=encoding)
      assert writeLen == f.write s
      f.close()
      let res = readFile fn
      assert dest == res, "expected "&dest.repr&" but got "&res.repr
    checkW "1\n2", when defined(windows): "1\r\n2" else: "1\n2"
    checkW "1\n2", "1\p2"  # same as above
    checkW "1\n2", "1\r2", newline="\r"
    checkW "我", "我", encoding="utf-8", writeLen=1
  
  proc cvtRet(oriStr: string): int {.EncodingIOEffects.}=
    let data = self.codec.encode(oriStr)
    discard writeAux(IOBase(self), data)
    oriStr.runeLen
    #TODO:opt dup call of runeLen
  writeImpl(self, s, cvtRet)

genW NoEncTextIOWrapper, self.write str s
genW      TextIOWrapper, self.write str s

#[
proc truncate*(self: IOBase): int{.discardable.} =
  runnableExamples:
    const fn = "tempfiletest"
    var f = open(fn, "w+")
    discard f.write("123")
    f.seek(0)
    f.truncate()
    assert f.read() == ""
    f.close()
  result = self.tell().int
  truncate self.fileno, result

proc truncate*(self: IOBase, size: int64): int64{.discardable.} =
  truncate self.fileno, size
  size
]#
# workaround,
#  a Nim's bug: when ref object+method+var+procCall
#   error: 'self_p0' is a pointer to pointer; did you mean to dereference it before applying '->' to it?
#   close__6958ZprogramZutilsZnimpylibZsrcZpylibZio_u643(&self_p0->Sup);
template base_close() =
  if self.closed: return
  self.closed = true
  self.file.close()
  
{.push raises: [].}
method close*(self: IOBase){.base.} = base_close()
method close*(self: RawIOBase) = base_close()
method close*(self: TextIOWrapper) =
  #procCall close IOBase(self)
  base_close()
  self.codec.close()
{.pop.}
