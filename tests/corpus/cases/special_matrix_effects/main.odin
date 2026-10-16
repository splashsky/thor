package main

import "core:fmt"

value :: proc(n: int) -> f64 {fmt.println(n); return f64(n)}

main :: proc() {
	m := matrix[2, 2]f64{value(1), value(2), value(3), value(4)}
	fmt.println(m[0, 1], m[1, 0])
}
