package main
main :: proc() {
	a: [2]bool
	b: [2]bool
	x := a & b
	y := a | b
	z := a ~ b
	w := ~a
	_, _, _, _ = x, y, z, w
}
