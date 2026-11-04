package main

A :: B
B :: int
value: A = 123

main :: proc() {
	other: int = value
	assert(other == 123)
}
