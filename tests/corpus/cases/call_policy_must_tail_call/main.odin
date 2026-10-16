package main
my_proc :: proc "c" (x: int) -> int { return x + 1 }
caller :: proc "c" (x: int) -> int {
	return #must_tail my_proc(x)
}
main :: proc() {
	y := caller(41)
	_ = y
}
