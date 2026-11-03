package main

main :: proc() {
	v: #simd[4]f32
	_ = swizzle(v, 0, 1, 2)
}
