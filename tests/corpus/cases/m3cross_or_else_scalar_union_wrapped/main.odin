package main
U :: union #no_nil {int, string}
main :: proc() {
	s: U = 1
	_ = (s) or_else (2)
	x: int = (s) or_else (2)
	_ = x
}
