package main
U :: union #no_nil {int, bool}
f :: proc(u: U) {}
main :: proc() { f(nil) }
