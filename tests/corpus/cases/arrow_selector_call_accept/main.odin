package main

Vec :: struct{x: int, f: proc(^Vec)}

main :: proc() {
	v: Vec
	p := &v
	p->f()
}

