package main

C :: enum {Red, Green}

f :: proc() {
	x := C.Nope
	_ = x
}

main :: proc() {
}
