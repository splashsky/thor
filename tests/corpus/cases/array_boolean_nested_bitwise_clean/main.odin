package main
main :: proc() {
	a: [2][2]bool
	b: [2][2]bool
	x := a & b
	y := ~a
	_, _ = x, y
}
