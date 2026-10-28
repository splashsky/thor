package main
main :: proc() { a: b32; x := (!a) & true; y: bool = x; _ = y }
