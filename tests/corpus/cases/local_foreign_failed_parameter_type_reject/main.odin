package main
main :: proc() { foreign { f :: proc(P: Missing, a: P) --- }; _ = f }
