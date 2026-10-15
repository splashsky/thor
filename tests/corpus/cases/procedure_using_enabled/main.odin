#+feature using-stmt
package main

import "core:fmt"

Point :: struct {x, y: int}

total :: proc(using point: Point) -> int {
	return x + y
}

main :: proc() {
	fmt.println(total(Point{3, 4}))
}
