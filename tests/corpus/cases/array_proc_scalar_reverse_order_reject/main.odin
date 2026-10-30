package main
P :: proc()
main :: proc() {
	a: [2]P
	b: P
	_ = b < a
}
