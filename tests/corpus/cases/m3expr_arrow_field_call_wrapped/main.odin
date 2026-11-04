package main

Object :: struct {apply: proc "contextless" (self: ^Object, value: int) -> int}
apply :: proc "contextless" (self: ^Object, value: int) -> int {return value}

main :: proc() {
	object := Object{apply}
	pointer := &object
	value := (pointer)->apply((7))
	_ = value
}
