package main

f :: proc(xs: ..$T) -> []T {return xs}
main :: proc() {a: []int; b := f(..a); c := f(..a); _, _ = b, c}
