package p

main :: proc() {
	a, b := 1, 2
	c, _ := a, b
	_, _, _ = a, b, c
}
