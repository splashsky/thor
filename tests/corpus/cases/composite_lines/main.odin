package main

import "core:fmt"

main :: proc() {
	a := ([]int{
		(1
		),
		2
	})
	type_with_lines :: struct {
		x: (^int),
		y: int
	}
	value := type_with_lines{x = nil, y = 3}
	fmt.println(a[0], a[1], value.x == nil, value.y)
}
