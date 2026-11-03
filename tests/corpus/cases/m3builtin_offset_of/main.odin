package main

Inner :: struct {
	a: u8,
	b: u32,
}
Outer :: struct {
	pad: u64,
	using inner: Inner,
}

#assert(offset_of(Inner, a) == 0)
#assert(offset_of(Inner, b) == 4)
#assert(offset_of(Outer, b) == 12)
#assert(type_of(offset_of(Inner, b)) == uintptr)

check :: proc(value: ^Outer) {
	#assert(offset_of(value.b) == 12)
}

main :: proc() {}
