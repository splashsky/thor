package main
main :: proc() {
	a: [2][2]int
	x := a + 1
	y := 1 & a
	eq := a == 1
	_, _, _ = x, y, eq
}
