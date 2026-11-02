package main
main :: proc() { foreign { f :: proc(Missing: bool, a: Missing) --- }; _ = f }
