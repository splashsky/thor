package main

import "core:fmt"

when false {
	pick :: 1
} else {
	pick :: 2
}

main :: proc() {
	fmt.println(pick)
}
