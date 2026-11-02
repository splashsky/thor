package main
main :: proc() { foreign { f :: proc(a: [1 / 0]int, b: [2 / 0]int) --- }; _ = f }
