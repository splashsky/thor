package main
main :: proc() { foreign { f :: proc(x: int = false) --- }; _ = f }
