package main

import "core:fmt"

Point :: struct {x: int}
accept :: proc(point: Point) -> bool {return point.x == 2}

main :: proc() {
	if (Point{1}).x == 1 {fmt.println("group")}
	if accept(Point{2}) {fmt.println("argument")}
	if point := (Point{3}); point.x == 3 {fmt.println("initializer")}
}
