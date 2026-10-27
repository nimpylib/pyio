
import pkg/pyerrors/oserr
template raise_ValueError*(s) = raise newException(ValueError, s)
proc raise_FileExistsError*(s: string) =
  raise newException(FileExistsError, s)

