package main
f :: proc() { true := 1; _ = true[missing, nil] }
main :: proc() {}
