package main

import "base:intrinsics"

Read :: intrinsics.unaligned_load
Write :: intrinsics.unaligned_store

read :: proc(p: ^i32) -> i32 {
	return Read(p)
}

write :: proc(p: ^i32, x: i32) {
	Write(p, x)
}

write_constant :: proc(p: ^i32) {
	Write(p, 42)
}

main :: proc() {}
