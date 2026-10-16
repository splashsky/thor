package main

import "core:fmt"

Box :: struct(T: typeid, N: int) #align(N) where N > 0 {value: T}
Unused :: struct(N: int) {value: struct #align(3) {x: u8}}

main :: proc() {
	x := Box(u8, 8){3}
	fmt.println(x.value, align_of(type_of(x)), size_of(type_of(x)))
}
