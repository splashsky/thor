package main

import "base:intrinsics"

main :: proc() {
	_ = (intrinsics.read_cycle_counter_frequency())
}
