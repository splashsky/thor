package main

import "base:intrinsics"

Count :: distinct i32

main :: proc() {
	n: Count
	b: bool
	f: f32
	p: rawptr
	c: cstring
	ptr: ^i32
	#assert(type_of(intrinsics.atomic_load(&n)) == Count)
	#assert(type_of(intrinsics.atomic_load(&b)) == bool)
	#assert(type_of(intrinsics.atomic_load(&f)) == f32)
	#assert(type_of(intrinsics.atomic_load(&p)) == rawptr)
	#assert(type_of(intrinsics.atomic_load(&c)) == cstring)
	#assert(type_of(intrinsics.atomic_load(&ptr)) == ^i32)
}
