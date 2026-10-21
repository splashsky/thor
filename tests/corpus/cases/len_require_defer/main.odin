package main
main :: proc() {
	s := "hi"
	defer len(s)
	_ = s
}
