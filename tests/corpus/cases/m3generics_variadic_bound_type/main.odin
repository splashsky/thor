package main

f :: proc(x: $T, xs: ..T) -> T {return x}
main :: proc() {a: i32; _ = f(a); _ = f(a, a, a)}
