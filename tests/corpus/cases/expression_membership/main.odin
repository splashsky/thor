package main

import "core:fmt"

main :: proc() {
	values := bit_set[0..=7]{1}
	fmt.println(1 in values == true, 2 not_in values, false || true && false)
}
