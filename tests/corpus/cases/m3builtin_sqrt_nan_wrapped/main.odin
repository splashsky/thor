package main

import "base:intrinsics"
import "core:fmt"

main :: proc() {
	fmt.printf("%016x %016x %016x\n", transmute(u64)f64(intrinsics.sqrt((0h7ff8000000000123))), transmute(u64)f64(intrinsics.sqrt((0hfff8000000000456))), transmute(u64)f64(intrinsics.sqrt((0h7ff0000000000789))))
}
