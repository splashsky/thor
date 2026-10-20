package main

p :: proc(x: ^f32) {}

main :: proc() {
	v := 7
	p(v)
}
