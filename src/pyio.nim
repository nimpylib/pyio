
import pkg/handy_sugars/trans_imp

impExpCwd pyio, [
  meths, openImpl, funcs,
]
import ./pyio/types
export types except NewlineType,
       file, `file=`,
       newline, `newline=`,
       encErrors, `encErrors=`,
       codec, `codec=`

