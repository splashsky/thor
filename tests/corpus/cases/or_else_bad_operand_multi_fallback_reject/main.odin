package main
pair :: proc() -> (int, int) { return 1, 2 }
main :: proc() { _ = 1 or_else pair() }
