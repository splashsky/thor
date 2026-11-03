package p

x: [3]u8 = 5
y: matrix[2,2]u8 = 5
f :: proc(a: ^int, r: f32) {
	b: [^]int = a
	c: rawptr = a
	d: complex64 = r
	_ = b
	_ = c
	_ = d
}
