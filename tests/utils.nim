
import pyio_open as io


const fn* = "tempfiletest2"

template doIOf(tencoding, mode, action): auto =
  block:
    var f{.inject.} = io.open(fn, mode, encoding=tencoding)
    let res = action
    f.close()
    res

proc `text Write`*(text, encoding: string): int{.discardable.} = doIOf(encoding, "w", f.write(text))
template `text Read`*(encoding: string): string = doIOf(encoding, "r", f.read)

const sufMode = "b"
const encoding = DefEncoding
proc `bin Write`*(text: string,): int{.discardable.} = doIOf(encoding, "w"&sufMode, f.write(text))
proc `bin Read`*(): string = doIOf(encoding, "r"&sufMode, f.read)



