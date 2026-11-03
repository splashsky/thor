package main

Vector :: distinct [3]i32
Pair :: distinct [2]i32

pick :: proc(value: Vector) -> Pair {
	#assert(type_of(swizzle(value, 2, 1, 0)) == Vector)
	#assert(type_of(swizzle(value, 2, 0)) == [2]i32)
	return swizzle(value, 2, 0)
}

main :: proc() {}
