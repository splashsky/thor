package main
main :: proc() { foreign { f :: proc(x: int = 1) --- }; _ = f }
