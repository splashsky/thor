package main

C :: enum {Red, Green, Blue}

f :: proc() -> C {
	return C.Green
}

main :: proc() {
}
