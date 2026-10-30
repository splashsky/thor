package main
main :: proc() {
	a: [2]string
	x := a == "x"
	y := "x" != a
	_, _ = x, y
}
