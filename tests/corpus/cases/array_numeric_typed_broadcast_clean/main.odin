package main
main :: proc() {
	a: [2]int
	v: int
	x := a + v
	y := v - a
	z := a % v
	w := a & v
	eq := a == v
	_, _, _, _, _ = x, y, z, w, eq
}
