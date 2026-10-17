package main

Vec :: struct {
	x, y: int,
}

main :: proc() {
	v := Vec{x = 1, z = 2}
	_ = v
}
