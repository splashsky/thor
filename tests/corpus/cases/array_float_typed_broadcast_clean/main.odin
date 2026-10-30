package main
main :: proc() {
	a: [2]f32
	v: f32
	x := a + v
	y := v * a
	_, _ = x, y
}
