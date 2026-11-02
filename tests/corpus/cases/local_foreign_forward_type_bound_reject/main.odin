package main
main :: proc() { foreign { f :: proc(a: Later, b: [1 / 0]int) --- }; Later :: int; _ = f }
