package main

import "core:fmt"

Pair :: struct(A, #by_ptr B: int) {a: [A]u8, b: [B]u8}

main :: proc() {
	p: Pair(2, 3)
	fmt.println(len(p.a), len(p.b), size_of(p))
}
