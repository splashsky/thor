package main
f :: proc(x: $T, #any_int y: int) {}
main :: proc() { x: u8 = 3; f(1, x) }
