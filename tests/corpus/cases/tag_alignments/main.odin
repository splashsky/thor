package main

import "core:fmt"

Aligned :: struct #align(16) {a: u8}
Minimum :: struct #min_field_align(2) {a: u8, b: u8}
Maximum :: struct #max_field_align(4) {a: u8, b: u64}

main :: proc() {
	fmt.println(size_of(Aligned), align_of(Aligned), offset_of(Minimum, b), offset_of(Maximum, b), align_of(Maximum))
}
