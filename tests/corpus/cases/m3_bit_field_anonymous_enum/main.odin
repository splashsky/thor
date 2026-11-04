package main

Bare :: bit_field u8 {a: enum u8 {X, Y} | 3}
Wrapped :: bit_field u8 {a: (enum u8 {X, Y}) | 3}

main :: proc() {
	bare: Bare
	wrapped: Wrapped
	_, _ = bare, wrapped
}
