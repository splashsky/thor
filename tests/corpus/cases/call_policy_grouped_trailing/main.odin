package main
my_proc :: proc(x: int) -> int { return x + 1 }
main :: proc() {
	y := #force_inline (my_proc(1))
	z := #force_inline my_proc(1) + 1
	_, _ = y, z
}
