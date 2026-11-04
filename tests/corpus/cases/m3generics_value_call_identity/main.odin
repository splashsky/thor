package main

f :: proc($N: $T) -> T {return N}
main :: proc() {a := f(3); b := f(3); c := f(4); _, _, _ = a, b, c}
