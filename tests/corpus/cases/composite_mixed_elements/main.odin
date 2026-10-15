package main

Point :: struct {x, y: int}

main :: proc() {
	p := Point{1, y = 2}
	_ = p
}
