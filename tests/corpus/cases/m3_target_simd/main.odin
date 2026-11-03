package main

main :: proc() {
	#assert(size_of(#simd[4]f32) == 16);     #assert(align_of(#simd[4]f32) == 16)
	#assert(size_of(#simd[16]u64) == 128); #assert(align_of(#simd[16]u64) == 128)
	#assert(size_of(#simd[64]u64) == 512); #assert(align_of(#simd[64]u64) == 512)
}
