package main
f :: proc(m: union {int, string}) { _ = m[missing, nil] }
main :: proc() {}
