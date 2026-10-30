package main
main :: proc() {
	a: [2][2]int
	b: [2][2]int
	x := a & b
	y := a &~ b
	_, _ = x, y
}
