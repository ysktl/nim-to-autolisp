version       = "0.1.0"
author        = "ysktl"
description   = "Build AutoLISP programs as a typed AST in Nim and emit .lsp source for drawing automation"
license       = "MIT"
srcDir        = "src"
installExt    = @["nim"]
bin           = @["autolispc"]
binDir        = "bin"

requires "nim >= 2.0.0"
