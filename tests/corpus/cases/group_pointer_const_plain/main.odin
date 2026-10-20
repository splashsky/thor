package main

p :: proc(x: ^int) {}

main :: proc() {
	c: int : 42
	p(c)
}
