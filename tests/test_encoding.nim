
import std/unittest

import pyio_open
import ncodecs

import ./utils

const
  I = "我"
  gbkEncodedI = "\xce\xd2"

suite "encoding":
  test "utf8":
    var f = open(fn, "w", encoding="utf-8")
    check f.write("我") == 1
    f.close()
    check binRead() == "我"
    var g = open(fn, "r", encoding="utf-8")
    check g.read() == "我"
    g.close()

  test "latin1":
    expect UnicodeEncodeError:
      discard textWrite(I, "latin1")
    block:
      let s = "abc"
      check textWrite(s, "latin1") == 3
      check binRead() == s

  test "gbk":
    when defined(js): skip()
    else:
      check textWrite(I, "gbk") == 1
      expect UnicodeDecodeError:
        discard textRead("utf-8")
      check binRead() == gbkEncodedI

