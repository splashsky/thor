package main
foreign { x, y: struct { a: int } }
main :: proc() { x = y; y = x }
