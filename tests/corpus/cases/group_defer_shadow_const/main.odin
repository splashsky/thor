package main

C := "outer"

main :: proc() {
	p := C
	_ = p
	_ = C
	C :: 7
}
