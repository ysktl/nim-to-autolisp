## Special forms and the small builtin set the emitter needs. Everything else
## is `call("name", ...)` or `raw(...)`.

import ./sexp

proc defunBody*(name: string, params, locals: openArray[string],
                body: openArray[LispNode]): LispNode =
  ## `(defun name (params / locals) body...)`. An empty parameter list renders
  ## `()`, never `nil`.
  var sig: seq[LispNode]
  for p in params: sig.add sym(p)
  if locals.len > 0:
    sig.add sym("/")
    for l in locals: sig.add sym(l)
  result = lst(sym("defun"), sym(name), lstFrom(sig))
  for b in body: result.items.add b

proc defun*(name: string, params, locals: openArray[string],
            body: varargs[LispNode]): LispNode =
  defunBody(name, params, locals, body)

proc setq*(name: string, value: LispNode): LispNode =
  call("setq", sym(name), value)

proc ifx*(test, then: LispNode, otherwise: LispNode = nil): LispNode =
  ## `(if test then)` or `(if test then otherwise)`. A Nim `nil` means "no else".
  if otherwise.isNil: call("if", test, then) else: call("if", test, then, otherwise)

proc progn*(body: varargs[LispNode]): LispNode = call("progn", body)

proc whileLoop*(test: LispNode, body: varargs[LispNode]): LispNode =
  result = call("while", test)
  for b in body: result.items.add b

proc repeatLoop*(count: LispNode, body: varargs[LispNode]): LispNode =
  result = call("repeat", count)
  for b in body: result.items.add b

proc foreachLoop*(variable: string, over: LispNode, body: varargs[LispNode]): LispNode =
  result = call("foreach", sym(variable), over)
  for b in body: result.items.add b

proc princ*(arg: LispNode = nil): LispNode =
  ## `(princ)` prints nothing, which is how a command returns quietly.
  if arg.isNil: call("princ") else: call("princ", arg)
