package main
add_one :: proc(x: int) -> int { return x + 1 }
add_two :: proc(x, y: int) -> int { return x + y }
add :: proc{add_one, add_two}
main :: proc() {
	a := add(20)
	b := add(20, 22)
	_, _ = a, b
}
