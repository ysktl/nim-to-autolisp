import std/unittest
import autolisp

suite "scaffold":
  test "the package imports and reports its version":
    check autolispVersion == "0.1.0"

  test "AutoLispError is catchable":
    expect AutoLispError:
      raiseAutoLisp("boom")
