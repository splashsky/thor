package main

import "core:fmt"

Point :: struct {x, y: int}
Record :: struct {
	using point: Point,
	name: string `json:"name"`,
}

main :: proc() {
	r := Record{point = {x = 3, y = 4}, name = "sample"}
	r.x += 2
	fmt.println(r.x, r.y, r.name, size_of(Point) == 2 * size_of(int))
}
