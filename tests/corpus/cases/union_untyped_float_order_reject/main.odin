package main
main :: proc() {
	u: union {f32, f64}
	_ = u < 1.5
}
