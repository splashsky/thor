package main

take :: proc(x: int) {}

main :: proc() {
	v := 7
	take(&v)
}
