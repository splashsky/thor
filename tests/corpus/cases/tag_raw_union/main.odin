package main

import "core:fmt"

Raw :: struct #raw_union {a: u32, b: u32}

main :: proc() {
	x := Raw{a = 17}
	fmt.println(x.b, size_of(Raw), offset_of(Raw, b))
	x.b = 23
	fmt.println(x.a)
}
