package main

Base :: struct { value: i64 }
Middle :: struct { pad_middle: u8, using ptr: ^Base }
Outer :: struct { pad_outer: u32, using middle: Middle }
Inner :: struct { pad_inner: u8, using embedded: Base }
Indirect :: struct { pad_indirect: u32, using pointer: ^Inner }

address :: proc(p: ^Base) -> rawptr {
	return rawptr(p)
}

main :: proc() {
	base: Base
	outer := Outer{middle = Middle{ptr = &base}}
	assert(address(&outer) == rawptr(&base))
	empty: Outer
	assert(address(&empty) == nil)
	inner: Inner
	indirect := Indirect{pointer = &inner}
	assert(address(&indirect) == rawptr(&indirect))
}
