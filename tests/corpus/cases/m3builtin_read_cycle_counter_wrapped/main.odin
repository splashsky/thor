package main

import "base:intrinsics"

#assert(type_of((intrinsics.read_cycle_counter())) == i64)

main :: proc() {
	_ = (intrinsics.read_cycle_counter())
}
