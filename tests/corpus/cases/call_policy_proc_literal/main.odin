package main
main :: proc() {
	f := #force_inline proc(x: int) -> int { return x + 1 }
	y := f(41)
	_ = y
}
