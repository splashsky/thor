package main

import "core:fmt"

main :: proc() {
	items := [3]int{3, 4, 5}
	scan: for value, index in items {
		fmt.println(value, index)
		if index == 1 do break scan
	}
	fmt.println("done")
}
