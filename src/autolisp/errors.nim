type AutoLispError* = object of CatchableError
  ## Raised by a smart constructor when its argument cannot be expressed in
  ## AutoLISP at all: an integer outside the 32-bit range, a non-finite real,
  ## a circle with a non-positive radius, a polyline with one vertex.

proc raiseAutoLisp*(msg: string) {.raises: [AutoLispError].} =
  raise newException(AutoLispError, msg)
