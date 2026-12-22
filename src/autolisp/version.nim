## The release number, read from autolisp.nimble at compile time so the CLI,
## the MCP server and the library report the same one.

import std/strutils

proc nimbleVersion(text: string): string =
  for line in text.splitLines:
    let parts = line.split('=', maxsplit = 1)
    if parts.len == 2 and parts[0].strip == "version":
      return parts[1].strip.strip(chars = {'"'})
  raiseAssert "autolisp.nimble has no version line"

const autolispVersion* = nimbleVersion(staticRead("../../autolisp.nimble"))
