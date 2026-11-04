package main

Base :: struct { value: i64 }
Middle :: struct { pad_middle: u8, using base: Base }
Outer :: struct { pad_outer: u32, using middle: Middle }
Empty :: struct {}
Ambiguous :: struct { pad: u8, using first: Empty, gap: u64, using second: Empty }

read :: proc(p: ^Base) -> i64 {
	return p.value
}

address :: proc(p: ^Empty) -> rawptr {
	return rawptr(p)
}

main :: proc() {
	item: Outer
	item.middle.base.value = 42
	assert(read(&item) == 42)
	ambiguous: Ambiguous
	assert(address(&ambiguous) == rawptr(&ambiguous.first))
}
