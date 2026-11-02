package main
main :: proc() { foreign { f :: proc(x: int = missing) --- }; _ = f }
