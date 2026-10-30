package main
main :: proc() {
	a: [2]bool
	b: bool
	x := a & true
	y := b | a
	z := a ~ (1 == 1)
	eq := a == true
	_, _, _, _ = x, y, z, eq
}
