package main

f :: proc($N: $T, xs: [N]$E) -> T {return N}
main :: proc() {a: [3]i32; _ = f(3, a)}
