package main
import "child"
f :: proc { child.fn }
use :: proc() -> int { return f(4) }
