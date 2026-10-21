package main
main :: proc() {
	a: [4]int
	p := &a
	n := len(p)
	_ = n
	_ = p
	_ = a
}
