package main

foo :: proc(s: string) {
	v := s + "x"
	_ = v
}

main :: proc() {
	foo("a")
}
