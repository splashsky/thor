package main
main :: proc() { v :: b32(true); #assert(!(!v)); x := !v; y: bool = x; _ = y }
