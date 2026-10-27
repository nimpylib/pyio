##[

## different from Python

### open
Its param: `closefd, opener`
is not implemented yet

]##

import std/[
  strutils, os,
]
#import ./os_impl/posix_like/truncate
#import ./os_impl/posix_like/isatty
#import ./signal_impl/state
#discard signal_global_state
#import ../pystring/[strimpl, strbltins]
#import ../pybytes/[bytesimpl, bytesbltins]
import pkg/vsyncio as nio
import pkg/ncodecs
import pkg/pyerrors/oserr
import pkg/pystrbytes_decl
import pkg/pywarnings
import pkg/vsyncio/extraMeth/m_isatty
import pkg/auditfunc as sys
import pkg/nimpatch/winOpenFileHandle

import ./[types, consts, funcs, utils,]

when defined(js):
  import pkg/jscompat/os  # fileExistsCompat
  template fileExistsInternal(p: string): bool = fileExistsCompat(p)
else:
  import std/encodings
  template fileExistsInternal(p: string): bool = fileExists(p)

proc isatty(p: CanIOOpenT): bool =
  when p is int:
    result = p.isatty()
  else:
    var f: nio.File
    if f.open($p, fmRead):
      result = f.isatty()
      f.close()


proc parseErrors(s: string): EncErrors = parseEnum[EncErrors](s, EncErrors.strict)
proc getPreferredEncoding(): string =
  when defined(js): "utf-8"
  else: getCurrentEncoding(true)  ## concrete ANSI when on Windows
const
  DefEncoding* = ""
  LocaleEncoding* = "locale"

proc toSet(s: string): set[char] =
  for c in s: result.incl c

const False=false
const True=true

template getBlkSize(fd: int): int = 0  # TODO: use fstat instead!
when defined(js):
  template getBlkSize(p: PathLike): int = 0
else:
  template getBlkSize(p: PathLike): int =
    getFileInfo($p, followSymlink=true).blockSize

proc norm_buffering(file: CanIOOpenT, buffering: var int): bool =
  ## returns line_buffering
  var line_buffering = False  # not used yet here
  if buffering == 1 or buffering < 0 and file.isatty():
      buffering = -1
      line_buffering = True
  if buffering < 0:
      buffering = DEFAULT_BUFFER_SIZE
      try:
          #bs = os.fstat(raw.fileno()).st_blksize
          let bs = getBlkSize file
          if bs > 1: buffering = bs
      except OSError: discard
  if buffering < 0: raise_ValueError("invalid buffering size")
  result = line_buffering

proc parseNewLineType(nl: string): NewLineType =
  case nl
  of DefNewLine: nlUniversal
  of "": nlUniversalAsIs
  of "\n": nlReturn
  of "\r\n": nlCarriageReturn
  of "\r": nlCarriage
  else:  # err like Python
    raise newException(ValueError, "illegal newline value: " & nl)

proc initNewLineMode(self: NoEncTextIOBase, newline: string) =
  self.newline = parseNewLineType newline

proc newNoEncTextIO*(file: nio.File, name: string,
    newline=DefNewLine): NoEncTextIOWrapper =
  result = NoEncTextIOWrapper(name: name)
  result.file = file
  result.initNewLineMode(newline)

proc newStdNoEncTextIO(file: nio.File, name: string, mode: string): NoEncTextIOWrapper =
  result = newNoEncTextIO(file, name)
  result.mode = mode

let
  stdin*  = newStdNoEncTextIO(nio.stdin,  "<stdin>",  "r")
  stdout* = newStdNoEncTextIO(nio.stdout, "<stdout>", "w")
  stderr* = newStdNoEncTextIO(nio.stderr, "<stderr>", "w")

proc initTextIO(encoding, errors, smode, newline: string): TextIOWrapper =
    var enc = encoding
    if enc == DefEncoding: enc = LocaleEncoding
    if enc == LocaleEncoding: enc = getPreferredEncoding()

    result = TextIOWrapper(mode: smode)
    result.encErrors = parseErrors errors
    result.codec = initNCodecInfo(enc, errors)
    result.initNewLineMode(newline)

template genOpenInfo(result: untyped; file; mode: static string, 
  buffering: var int,
  encoding,
  errors,
  newline: string,
  resMode: var FileMode
) =
  ## returns is binary
  bind toSet, raise_ValueError, repr, warn,
    True, False, DeprecationWarning, RuntimeWarning,
    initTextIO,
    TextIOWrapper, 
    RawIOBase, BufferedIOBase, BufferedReader, BufferedWriter, BufferedRandom,
    DefErrors, DefEncoding, norm_buffering,
    FileMode, PathLike, fileExistsInternal
  const
    modes = toSet mode
    allSet = toSet("axrwb+tU")
  when len(modes - allSet)!=0 or len(mode) > len(modes):
      raise_ValueError("invalid mode: $#" % mode.repr)
  const
    creating = 'x' in modes
    writing = 'w' in modes
    appending = 'a' in modes
    updating = '+' in modes
    text = 't' in modes
    binary = 'b' in modes
  const
    reading = 
      when 'U' in modes:
          when creating or writing or appending or updating:
              raise_ValueError("mode U cannot be combined with 'x', 'w', 'a', or '+'")
          warn("'U' mode is deprecated",
                        DeprecationWarning, 2)
          True
      else:
          'r' in modes
  when text and binary:
      raise_ValueError("can't have text and binary mode at once")
  when int(creating) + int(reading) + int(writing) + int(appending) > 1:
      raise_ValueError("can't have read/write/append mode at once")
  when not (creating or reading or writing or appending):
      raise_ValueError("must have exactly one of read/write/append mode")
  when binary:
    if (encoding != DefEncoding):
      raise_ValueError("binary mode doesn't take an encoding argument")
  when binary:
    if (errors != DefErrors):
      raise_ValueError("binary mode doesn't take an errors argument")
  #if binary and newline is not None: raise_ValueError("binary mode doesn't take a newline argument")
  when binary:
    if buffering == 1:
      warn("line buffering (buffering=1) isn't supported in binary " &
                    "mode, the default buffer size will be used",
                    RuntimeWarning, 2)
  # raw = FileIO( ... )
  let _ = norm_buffering(file, buffering)  # line_buffering is not used yet
  when not binary:
    if buffering == 0:
        raise_ValueError("can't have unbuffered text I/O")

  when binary:
    var result: RawIOBase
    if buffering == 0:
      result = FileIO()
    else:
      result = FileIO() # XXX: currently it's FileIO but is buffered in fact
      #[
      when updating:
        result = BufferedRandom()
      elif creating or writing or appending:
        result = BufferedWriter()
      elif reading:
        result = BufferedReader()
      else:
        raise_ValueError("unknown mode: $#" % mode.repr)
      ]#
  else:
    var result = initTextIO(encoding, errors, mode, newline)
    # TextIOWrapper( ...line_buffering)

  let nmode =
    when updating:
      when reading: FileMode.fmReadWriteExisting  # "r+", must not truncate
      else: FileMode.fmReadWrite  # "w+" / "a+"(XXX: 'a+' not fully supported)
    elif creating:
      when file is PathLike:
        if fileExistsInternal $file:
          raise_FileExistsError("File exists: $#" % file.repr)
      FileMode.fmWrite
    elif reading: FileMode.fmRead
    elif writing: FileMode.fmWrite
    elif appending: FileMode.fmAppend
    else: doAssert false;FileMode.fmRead  # impossible
  resMode = nmode

when defined(js):
  import pkg/errno/errnoUtils  # getErrno
  proc raiseOsOrFileNotFoundError[T](file: PathLike[T]) =
    file.raiseExcWithPath(getErrno().OSErrorCode)
  proc raiseOsOrFileNotFoundError(file: int) =
    raiseExcWithPath($file, getErrno().OSErrorCode)

  proc initBufAsPy*(nfile: var nio.File, buf: int) = discard
else:
  proc c_setvbuf(f: nio.File, buf: pointer, mode: cint, size: csize_t): cint {.
    importc: "setvbuf", header: "<stdio.h>".}
  let
    IOFBF {.importc: "_IOFBF", nodecl.}: cint
    IOLBF {.importc: "_IOLBF", nodecl.}: cint
    # NOTE: For Win32, the behavior is the same as _IOFBF - Full Buffering
    IONBF {.importc: "_IONBF", nodecl.}: cint

  proc raiseOsOrFileNotFoundError[T](file: PathLike[T]) = file.raiseExcWithPath()
  proc raiseOsOrFileNotFoundError(file: int) = raiseExcWithPath($file)

  proc initBufAsPy*(nfile: var nio.File, buf: int) =
    ## init buffering as Python's
    var (bfMode, bfSize) =
      if buf == 1: (IOLBF, 0)
      elif buf > 0 and buf.uint <= high(uint):
        (IOFBF, buf)
      elif buf == 0:
        (IONBF, 0)
      else: doAssert false;(typeof(IOFBF)(0), 0)
    discard c_setvbuf(nfile, nil, bfMode, cast[csize_t](bfSize))

template openImpl(result: untyped;
  file, mode1;
  buffering: int,
  encoding1,
  errors1,
  newline1: typed
  #,closefd=True, opener
) =
  bind genOpenInfo, initTextIO,
    FileMode, FileHandle,
    open, `file=`

  var buf = buffering
  var
    nmode: FileMode
  const smode = $mode1
  genOpenInfo(result, file, smode, buf,
      encoding = encoding1, errors=errors1, newline=newline1, resMode=nmode)
  
  var nfile: nio.File
  sys.audit("open", file, smode)  ## XXX: PY-DIFF: 3rd arg shall be flags
  when file is int:
    let succ = open(nfile, FileHandle file, mode=nmode)
  else:
    let succ = open(nfile, $file, mode=nmode)
  # Nim/Python:
  #  The file handle associated with the resulting File is not inheritable.
  if not succ:
    file.raiseOsOrFileNotFoundError()
  nfile.initBufAsPy(buf)
  
  `file=` result, nfile  # cannot write as .file= 

template open*(
  file: int, mode: static[string|char] = "r",
  buffering: int = -1,
  encoding: string = DefEncoding, 
  errors: string = DefErrors,  # in Python, the default None/invalid string means "strict"
  newline: string|char = DefNewLine,
  #closefd=True, opener
): untyped =
  bind openImpl
  (proc (): auto =
    openImpl(res,
      file, mode,
      buffering,
      encoding, 
      errors,
      newline)
    res)()

template open*[S](
  file: PathLike[S], mode: static[string|char] = "r",
  buffering: int = -1,
  encoding: string = DefEncoding, 
  errors: string = DefErrors,  # in Python, the default None/invalid string means "strict"
  newline: string|char = DefNewLine,
  #closefd=True, opener
): untyped =
  ## WARN:
  ## 
  ## - `line buffering` is not support for Win32
  ## - `errors` is not just ignored, always 'strict'
  
  # TODO: impl line_buffering, at least for write
  runnableExamples:
    const fn = "tempfiletest"
    const nonfn = r"   \:/ $&* "
    doAssertRaises LookupError:
      # raise LookupError instead of FileNotFoundError (like Python)
      discard open(nonfn, encoding="this is a invalid enc")
    doAssertRaises FileNotFoundError:
      discard pyio_open.open(nonfn)  # an invalid filename, never existing
    block Write:
      var f = open(fn, "w",  encoding="utf-8")
      let ret = f.write("123\r\n")
      when defined(windows):
        assert ret == 6  # Universal Newline, written "123\r\r\n"
      else:
        assert ret == 5  # written "123\r\n"
      assert not f.closed
      f.close()
      assert f.closed
      assert readFile(fn) == (when defined(windows):"123\r\r\n" else:"123\r\n")
    block Read:
      var f = open(fn, 'r')
      let uniLineRes = f.read() # Universal Newline, "123\r\n\n" -> "123\n\n"
      assert uniLineRes == (when defined(windows):"123\n\n" else:"123\n")
      f.close()
  bind openImpl
  (proc (): auto =
    openImpl(res,
      file, mode,
      buffering,
      encoding, 
      errors,
      newline)
    res)()
