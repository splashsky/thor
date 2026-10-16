package main

import "core:fmt"

Bits :: bit_field u16 {ready: bool | 1, count: u8 | 3 `tag`, value: u16 | 12}

main :: proc() {
	b := Bits{ready = true, count = 5, value = 1000}
	fmt.println(b.ready, b.count, b.value)
	b.count = 3
	b.value += 1
	fmt.println(b.ready, b.count, b.value)
}
