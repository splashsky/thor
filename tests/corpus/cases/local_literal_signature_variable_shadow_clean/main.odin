package main
main :: proc() { int := 1; q(1); q :: proc(x: int) {}; _ = int }
