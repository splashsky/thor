package main

Vec :: struct{x: int}

main :: proc() {
	v: Vec
	p := &v
	y := p->x
	_ = y
}

