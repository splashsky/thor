package main
f :: proc(#any_int x: int) {}
main :: proc() { x: u8 = 3; f(x) }
