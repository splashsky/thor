package main
U :: union #no_nil {int, bool}
main :: proc() { a := [1]U{nil}; _ = a }
