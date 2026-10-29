
import ./utils
import std/[unicode, strutils]
import std/unittest

import pyio_open as io

suite "newline":
  test "write+read":
    checkpoint "to write"
    var f = open(fn, "w")
    let ret = f.write("123\r\n")
    when defined(windows):
      check ret == 6  # Universal Newline, written "123\r\r\n"
    else:
      check ret == 5  # written "123\r\n"
    f.close()
    check binRead() == (when defined(windows):"123\r\r\n" else:"123\r\n")

    checkpoint "to read"
    f = open(fn, 'r')
    let uniLineRes = f.read() # Universal Newline, "123\r\n\n" -> "123\n\n"
    check uniLineRes == (when defined(windows):"123\n\n" else:"123\n")
    f.close()

  test "read":
    binWrite "abc\r\n123\n-\r_"
    proc check(ls: varargs[string], newline: string) =
      var f = io.open(fn, newline=newline)
      for l in ls:
        let s = f.readline()
        check s == l
      f.close()

    check "abc\n", "123\n", "-\n", "_", newline=io.DefNewLine
    check "abc\r\n", "123\n", "-\r", "_", newline=""
    check "abc\r", "\n123\n-\r", "_", newline="\r"
    check "abc\r\n", "123\n", "-\r_", newline="\n"
    check "abc\r\n", "123\n-\r_", newline="\r\n"

  test "write":
    proc checkW(s, dest: string, newline=io.DefNewLine, encoding=io.DefEncoding) =
      var f = io.open(fn, 'w', newline=newline, encoding=encoding)
      let expectLen = if newline == "\r\n": s.runeLen + s.count('\n') else: s.runeLen
      check f.write(s) == expectLen
      f.close()
      check binRead() == dest

    checkW "1\n2", (when defined(windows): "1\r\n2" else: "1\n2")
    checkW "1\n2", "1\r2", newline="\r"
    checkW "1\n2", "1\r\n2", newline="\r\n"
    checkW "我\n你", "我\n你", encoding="utf-8"

