package main
f :: proc(#any_int x: u8) {}
main :: proc() { x: i64 = 999; f(x) }
