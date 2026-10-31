package main
E :: enum {A, B}
main :: proc() { e: E; _ = e or_else Missing }
