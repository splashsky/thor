package main
U :: distinct union #no_nil {int, bool}
main :: proc() { x := [1]U{nil}; _ = x }
