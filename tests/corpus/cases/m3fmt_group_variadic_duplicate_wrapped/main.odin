package main
one :: proc(value: ([]($T))) {}
many :: proc(values: ..($T)) {}
push :: proc{one, many}
main :: proc() {}
