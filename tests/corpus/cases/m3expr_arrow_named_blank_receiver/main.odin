package main

E :: enum {A}
Object :: struct {apply: proc "contextless" (_: ^Object, v: E) -> E}
apply :: proc "contextless" (_: ^Object, v: E) -> E {return v}

main :: proc() {
	object := Object{apply}
	pointer := &object
	value := pointer->apply(v = .A)
	_ = value
}
