package main
main :: proc() {
	a: [2]f32
	v: f32
	a += v
	a /= v
	_ = a
}
