package main

f :: (proc(a: matrix[($R), ($C)]($T), b: matrix[(R), (C)](T)) -> int {return R + C})
main :: proc() {
	a: matrix[2, 3]f32
	b: matrix[2, 3]f32
	_ = (f)((a), (b))
}
