package main

Object :: struct {apply: proc "contextless" (self: ^Object, value: int) -> int}
object: Object
count: int
get :: proc "contextless" () -> ^Object {count += 1; return &object}
apply :: proc "contextless" (self: ^Object, value: int) -> int {return value}

main :: proc() {
	object.apply = apply
	value := get()->apply(7)
	assert(value == 7 && count == 1)
}
