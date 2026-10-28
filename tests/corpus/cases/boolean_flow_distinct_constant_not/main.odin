package main
main :: proc() { D :: distinct b32; v :: D(true); #assert(!(!v)); x := !v; y: bool = x; _ = y }
