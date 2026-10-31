package main
E :: enum {A, B}
D :: distinct E
main :: proc() { e: D; _ = e or_else 1 }
