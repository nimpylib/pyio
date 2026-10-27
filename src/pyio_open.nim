
import pkg/handy_sugars/trans_imp

impExpCwd pyio_open, [
  meths, openImpl, funcs,
]
import pyio_open/types
export types except NewlineType,
       file, `file=`,
       newline, `newline=`,
       encErrors, `encErrors=`,
       codec, `codec=`

