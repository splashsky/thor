package main
main :: proc() {
	s := "hi"
	x := cap(s)
	_ = x
	_ = s
}
