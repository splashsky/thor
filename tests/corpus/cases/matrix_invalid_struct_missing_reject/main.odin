package main
f :: proc(m: struct {x: int}) { _ = m[missing, nil] }
main :: proc() {}
