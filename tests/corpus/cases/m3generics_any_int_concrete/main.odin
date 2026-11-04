package main

f :: proc(#any_int x: int, y: $T) -> T {return y}
main :: proc() {a: u8; b: i32; _ = f(a, b)}
