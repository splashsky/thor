package main

Vec :: struct {
	x, y: int,
}

main :: proc() {
	v := Vec{x = "s", y = 2}
	_ = v
}
