package main

identity :: proc(value: $T) -> T {return value}
apply :: proc(callback: $F) -> int {return callback(1)}

main :: proc() {
	a: proc(int) -> int = identity
	b: proc(int) -> int = identity
	c: proc(int) -> int = (identity)
	d: proc(int) -> int = (identity)
	e: proc(int) -> int = ((identity))
	assert(a == b && a != nil && c == nil && d == nil && e == nil)
	assert(a(2) == b((3)) - 1)
	first: proc(cb: proc(first: int) -> int) -> int = apply
	second: proc(cb: proc(second: int) -> int) -> int = apply
	assert(first != nil && second != nil && first != second)
	answer: proc(cb: proc(first: int) -> (answer: int)) -> int = apply
	other: proc(cb: proc(first: int) -> (other: int)) -> int = apply
	assert(answer != nil && other != nil && answer != other)
}
