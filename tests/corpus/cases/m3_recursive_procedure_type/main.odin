package main

T :: proc(x: T)
f :: proc(x: T) {}

main :: proc() {
	p: T = f
	_ = p
}
