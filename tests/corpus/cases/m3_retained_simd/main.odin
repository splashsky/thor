package main

Scalar :: distinct f32
#assert(#simd[4]Scalar == #simd[4]Scalar)
#assert(#simd[4]f32 != [4]f32)
#assert(#simd #simd [4]f32 == #simd[4]f32)
#assert(size_of(#simd[4]f32) == 16)
#assert(align_of(#simd[4]f32) == 16)
#assert(size_of(#simd[64]bool) == 64)
P :: #simd[4]rawptr

main :: proc() {}
