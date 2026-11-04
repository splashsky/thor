package main

A :: B
B :: int
Wrapped :: (B)
value: A = 123

main :: proc() {
	other: int = value
	wrapped: Wrapped = other
	assert(other == 123)
	assert(wrapped == other)
}
