package main

f :: (proc(a: matrix[($R), ($C)]($T), b: matrix[(R), (C)](T)) {})
main :: proc() {
	a: matrix[2, 3]f32
	b: matrix[3, 2]f32
	(f)((a), (b))
}
