package main
f :: proc(x: int) { local := 1; local, x = 1, 2, 3; _ = local }
main :: proc() {}
