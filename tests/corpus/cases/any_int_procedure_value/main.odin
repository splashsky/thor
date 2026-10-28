package main
P :: proc(#any_int x: int)
f :: proc(x: int) {}
main :: proc() { p: P = f; x: u8 = 1; p(x) }
