package main

import "core:fmt"

emit :: proc(value: int) -> int {
	fmt.println("value", value)
	return value
}

main :: proc() {
	fmt.println(cast(f64)emit(3) / 2, transmute(u32)f32(1), cast(^int)nil == nil)
}
