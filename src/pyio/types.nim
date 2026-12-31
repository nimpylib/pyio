
import pkg/pystrbytes_decl

import pkg/ncodecs
import pkg/vsyncio as nio
import pkg/pyerrors/oserr
import pkg/pyio_abc as io_abc # PathLike
export io_abc except `$`
export FileNotFoundError
export DefErrors, LookupError

type
  IOBase* = ref object of RootObj
    closed*: bool
    file: nio.File # Python does not have this field, but we can use, as here's Nim

template genProperty(Self; attr; T) {.dirty.} =
  # XXX: `var T` as `NCodecInfo` shall not be copy-ed
  func attr*(self: Self): var T {.inline.} = self.attr  ## internal
  func `attr=`*(self: Self; a: sink T) {.inline.} =
    self.attr = a

genProperty IOBase, file, nio.File

type
  UnsupportedOperation* = object of PyOSError # and ValueError

type
  NewlineType* = enum  ## internal
    nlUniversal      ## Universal Newline mode and always use \n
    nlUniversalAsIs  ## Universal Newline mode but returns newline AS-IS
    nlReturn
    nlCarriageReturn
    nlCarriage


type
  TextIOBase* = ref object of IOBase
    newline: NewlineType
  NoEncTextIOWrapper* = ref object of TextIOBase
    ## no encoding conversion is performed on underlying file.
    ## used for those stream whose encoding is alreadly utf-8
    ##
    ## no encoding conversion, however newline conversion is performed
    name*: PyStr
    mode*: PyStr

  TextIOWrapper* = ref object of NoEncTextIOWrapper
    encErrors: EncErrors  ## do not use string, so is always valid
    codec: NCodecInfo

genProperty TextIOBase, newline, NewlineType

genProperty TextIOWrapper, encErrors, EncErrors
genProperty TextIOWrapper, codec, NCodecInfo

func encoding*(s: TextIOWrapper): PyStr = s.codec.name
func errors*(s: TextIOWrapper): PyStr = $s.codec.errors

type
  RawIOBase* = ref object of IOBase
  FileIO* = ref object of RawIOBase

  BufferedIOBase* = ref object of IOBase
  BufferedRandom* = ref object of BufferedIOBase
  BufferedReader* = ref object of BufferedIOBase
  BufferedWriter* = ref object of BufferedIOBase

