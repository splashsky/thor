package main

f :: proc($N: $T) -> T {return N}
main :: proc() {n := 3; _ = f(n)}
