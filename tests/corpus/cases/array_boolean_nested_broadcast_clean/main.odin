package main
main :: proc() {
	a: [2][2]bool
	b: bool
	x := a & b
	y := false | a
	_, _ = x, y
}
