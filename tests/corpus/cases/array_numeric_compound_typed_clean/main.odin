package main
main :: proc() {
	a: [2]int
	v: int
	a += v
	a %= v
	a &= v
	_ = a
}
