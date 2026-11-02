package main
E :: enum {A, B}
U :: union {E, int}
main :: proc() { x: U = .B; _ = x }
