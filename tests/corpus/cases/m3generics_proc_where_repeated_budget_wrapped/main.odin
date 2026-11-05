package main
f :: proc(x: $T) where (false) {}
main :: proc() {(f)((1)); (f)((true))}
