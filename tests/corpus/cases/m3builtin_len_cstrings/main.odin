package main

L :: len

lengths :: proc(x: cstring, y: cstring16) -> (int, int) {
	return L(x), L(y)
}

unsigned_length :: proc(x: cstring) -> uint {
	return L(x)
}

main :: proc() {}
