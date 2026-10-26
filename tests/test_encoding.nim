
import std/unittest

import ncodecs

import ./utils

const
  I = "我"
  gbkEncodedI = "\xce\xd2"

suite "encoding":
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

