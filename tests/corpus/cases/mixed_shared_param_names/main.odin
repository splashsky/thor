package main
f :: proc(string, y: int) -> int { return y }
main :: proc() {
	a := f(1, 2)
	_ = a
}
