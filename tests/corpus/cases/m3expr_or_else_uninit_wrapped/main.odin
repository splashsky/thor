package main
pair :: proc "contextless" () -> (int, bool) {return 1, false}
main :: proc() {a := pair() or_else (---); _ = a}
