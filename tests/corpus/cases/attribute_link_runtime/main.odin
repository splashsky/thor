package main

import "core:fmt"

main :: proc() {
	@(link_name="attribute_local_value")
	f :: proc() -> int {
		return 7
	}
	fmt.println(f())
}
