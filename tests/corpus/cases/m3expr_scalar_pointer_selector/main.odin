package main

Alias :: int
Count :: distinct int

main :: proc() {
	value: Alias
	named: Count
	pointer: ^Count
	_ = value.foo
	_ = named.foo
	_ = pointer.foo
}
