package main

Record :: struct { a, b: int }

main :: proc() {
	x := 3
	bare := Record{a = x}
	wrapped: Record = {b = (x)}
	assert(bare.a == 3 && bare.b == 0)
	assert(wrapped.a == 0 && wrapped.b == 3)
}
