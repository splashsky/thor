package main
f :: proc(#any_int x: int) {}
main :: proc() { x: f32 = 3; f(x = x) }
