package main

Point :: struct {x: int}
callback :: proc(using point: Point) -> int {return x}

main :: proc() {}
