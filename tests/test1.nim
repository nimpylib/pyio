import std/unittest

import pyio_open as io
import ./utils

test "closed":
  let f = io.open(currentSourcePath(), "r")
  check not f.closed
  f.close()
  check f.closed

test "binary I/O":
  binWrite "abc"
  check binRead() == "abc"

test "seek/tell (binary)":
  binWrite "abcdef1234567890"
  var f = io.open(fn, "r+b")
  defer: f.close()
  check f.seek(3) == 3
  check $f.read(3) == "def"
  check f.tell() == 6
  check f.seek(0, io.SEEK_END) == 16
  check f.seek(-10, io.SEEK_CUR) == 6
  var g = io.open(fn, "r")
  check g.seek(0) == 0  # text seek: positional reset
  g.close()

test "exceptions":
  expect FileNotFoundError:
    discard io.open("__file_that_does_not_exist__", "r")
  expect LookupError:
    # raise LookupError instead of FileNotFoundError (like Python)
    discard io.open(fn, encoding="this is a invalid enc")

