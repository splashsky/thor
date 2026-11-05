package main
main :: proc() {
	s := 1
	_ = (s) or_else (2)
	(s) or_else (unreachable())
}
