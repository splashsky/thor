package main
main :: proc() {
	a: [4]int
	n := cap(a)
	_ = n
	_ = a
}
