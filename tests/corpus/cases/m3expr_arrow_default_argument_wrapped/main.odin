package main

Object :: struct {apply: proc "contextless" (self: ^Object, v: int = (1)) -> int}
apply :: proc "contextless" (self: ^Object, v: int = (1)) -> int {return v}

main :: proc() {
	object := Object{apply}
	pointer := &object
	value := (pointer)->apply()
	_ = value
}
