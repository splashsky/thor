package main
main :: proc() {
	s := "hi"
	n := len(s, x = s)
	_ = n
	_ = s
}
