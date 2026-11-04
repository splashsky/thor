package main

Index :: enum {A, B, C}
Gap :: enum {A = 2, B = 5}
Point :: struct {x, y: int}

#assert(len([Index]u8) == 3)
#assert(len(#sparse[Gap]u8) == 4)
#assert(len(#simd[4]u16) == 4)
#assert(cap(#simd[4]u16) == 4)
#assert(cap([dynamic; 7]u8) == 7)
#assert(len(#soa[5]Point) == 5)
#assert(cap(#soa[5]Point) == 5)

main :: proc() {
	fixed: [dynamic; 7]u8
	slice: #soa[]Point
	growing: #soa[dynamic]Point
	_ = len(fixed)
	_ = len(slice)
	_ = len(growing)
	_ = cap(growing)
}
