package main
main :: proc() { foreign { f :: proc(p: ^[1 / 0]int) --- }; _ = f }
