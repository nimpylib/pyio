
import pkg/vsyncio as nio
import pkg/vsyncio/extraMeth/m_isatty

import ./[types, utils,]

func checkClosed(self: IOBase, msg: string) =
  if self.closed:
      raise_ValueError(msg)
func checkClosed(self: IOBase) = self.checkClosed(
      "I/O operation on closed file.")

func enter*[IO: IOBase](self: IO): IO =
  self.checkClosed()
  self
template exit*(self: IOBase, args: varargs[untyped]) = self.close()

proc isatty*(f: IOBase): bool = f.file.isatty()  # js' tty detection reads global state
# so not `func`
