package p
f :: proc(a: bool) {
	x: f32 = 1 if a else 2
	y: any = 1 if a else 2
	_, _ = x, y
}
