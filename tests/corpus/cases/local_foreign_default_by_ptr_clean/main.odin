package main
main :: proc() { z := 1; _ = z; foreign { f :: proc(#by_ptr x: int = 1) --- }; _ = f }
