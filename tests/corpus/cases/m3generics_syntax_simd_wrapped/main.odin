package main

f :: (proc(a: (#simd[($N)]($T)), b: (#simd[(N)](T))) -> int {return N})
main :: proc() {
	a, b: #simd[4]f32
	_ = (f)((a), (b))
}
