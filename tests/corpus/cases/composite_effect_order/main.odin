#+feature dynamic-literals
package main

import "core:fmt"

Pair :: struct {x, y: int}

mark :: proc(value: int) -> int {
	fmt.println("value", value)
	return value
}

main :: proc() {
	p := Pair{y = mark(2), x = mark(1)}
	a := [4]int{2 = mark(3), 0..<2 = mark(4), 3 = mark(5)}
	m := map[int]int{mark(6) = mark(7), mark(8) = mark(9)}
	defer delete(m)
	fmt.println(p.x, p.y, a[0], a[1], a[2], a[3], m[6], m[8])
}
