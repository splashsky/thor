package main

import "base:intrinsics"
import "core:fmt"

main :: proc() {
	fmt.printf("%016x %016x\n", transmute(u64)f64(intrinsics.sqrt((-1.0))), transmute(u64)f64(intrinsics.sqrt((0hfff0000000000000))))
}
