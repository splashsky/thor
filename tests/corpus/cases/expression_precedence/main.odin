package main

import "core:fmt"

main :: proc() {
	fmt.println(1 + 2 * 3, 20 - 6 - 2, 128 >> 2 * 2, 1 | 2 << 3, -7 %% 3)
	fmt.println(true || false && false, (1 + 2) * 3, ~u8(0))
}
