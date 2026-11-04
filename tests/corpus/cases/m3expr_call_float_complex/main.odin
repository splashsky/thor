package main

F :: distinct f32
C :: distinct complex64
small :: proc "contextless" (value: complex32) {}
medium :: proc "contextless" (value: C) {}
large :: proc "contextless" (value: quaternion256) {}
variadic :: proc "contextless" (values: ..quaternion128) {}

main :: proc() {
	a: f16
	b: F
	c: f64
	small(a)
	(medium)(value = b)
	large(c)
	variadic(b)
}
