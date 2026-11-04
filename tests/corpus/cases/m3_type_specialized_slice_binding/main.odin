package main
S :: distinct []int
identity :: proc(value: $T/[]$E) -> T {
	element: E
	_ = element
	return value
}
main :: proc() {
	value: S
	result := identity(value)
	#assert(type_of(result) == S)
}
