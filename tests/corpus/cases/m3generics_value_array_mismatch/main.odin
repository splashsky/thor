package main

f :: proc($N: $T, xs: [N]$E) -> T {return N}
main :: proc() {a: [4]i32; _ = f(3, a)}
