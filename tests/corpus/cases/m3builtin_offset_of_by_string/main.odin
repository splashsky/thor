package main

Inner :: struct {
	a: u8,
	b: u32,
}
Outer :: struct {
	pad: u64,
	using inner: Inner,
}

Offset :: offset_of_by_string
#assert(Offset(Inner, "a") == 0)
#assert(Offset(Inner, "b") == 4)
#assert(Offset(Outer, "b") == 12)
#assert(type_of(Offset(Inner, "b")) == uintptr)

main :: proc() {}
