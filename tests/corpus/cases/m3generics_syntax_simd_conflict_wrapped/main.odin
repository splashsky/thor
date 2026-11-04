package main

f :: (proc(a: (#simd[($N)]($T)), b: (#simd[(N)](T))) {})
main :: proc() {
	a: #simd[4]f32
	b: #simd[8]f32
	(f)((a), (b))
}
