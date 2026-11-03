package main

Vector :: #simd[4]f32
Pair :: #simd[2]f32

pick :: proc(value: Vector) -> Pair {
	#assert(type_of(swizzle(value, 3, 2)) == #simd[2]f32)
	#assert(type_of(swizzle(value, 3, 2, 1, 0)) == #simd[4]f32)
	return swizzle(value, 3, 2)
}

main :: proc() {}
