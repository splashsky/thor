package main
f :: proc(x: []int) { x := x; x = nil; _ = x }
main :: proc() {}
