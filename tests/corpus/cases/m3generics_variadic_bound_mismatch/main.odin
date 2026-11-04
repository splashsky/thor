package main

f :: proc(x: $T, xs: ..T) -> T {return x}
main :: proc() {a: i32; b: bool; _ = f(a, b)}
