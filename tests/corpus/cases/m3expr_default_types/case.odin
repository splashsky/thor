package p

consume :: proc(i: int, f: f64, c: complex128, q: quaternion256, r: rune, s: string, b: bool) {}
test :: proc() {
	i := 1
	f := 1e-0
	c := 1i
	q := 1j
	r := 'a'
	s := "x"
	b := true
	consume(i, f, c, q, r, s, b)
}
