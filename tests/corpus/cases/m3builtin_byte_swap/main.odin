package main

import "base:intrinsics"

Swap :: intrinsics.byte_swap
Word :: distinct u32

word :: proc(x: Word) -> Word {
	return Swap(x)
}

literal :: proc() -> int {
	return Swap(513)
}

floating :: proc(x: f32) -> f32 {
	return Swap(x)
}

main :: proc() {}
