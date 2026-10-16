package main
f :: proc(a: int, b := 2) -> int { return a + b }
main :: proc() {
	a := f(1)
	_ = a
}
