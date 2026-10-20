package main
P :: proc "c" (x: int)
Q :: proc(x: int)
main :: proc() {
	p: P = nil
	q: Q = nil
	_ = p == q
}
