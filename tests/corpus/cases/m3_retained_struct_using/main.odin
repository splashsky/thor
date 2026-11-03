package main

Inner :: struct {x: u32, y: u16}
Middle :: struct {using i: Inner, z: u8}
Outer :: struct {pad: u8, using m: Middle}
Array_Fields :: struct {pad: u8, using v: [4]u16}

#assert(offset_of(Outer, x) == 4)
#assert(offset_of(Outer, y) == 8)
#assert(offset_of(Outer, z) == 12)
#assert(offset_of(Array_Fields, x) == 2)
#assert(offset_of(Array_Fields, g) == 4)
#assert(offset_of(Array_Fields, a) == 8)
#assert(struct {using _: Inner} == struct {using Inner})
#assert(struct {using i: Inner} != struct {i: Inner})

main :: proc() {
	value: Outer
	value.x = 7
	_ = value.m.i.x
}
