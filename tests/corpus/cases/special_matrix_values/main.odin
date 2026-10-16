package main

import "core:fmt"

main :: proc() {
	a := matrix[2, 2]f64{1, 2, 3, 4}
	b := matrix[2, 2]f64{5, 6, 7, 8}
	c := a * b
	fmt.println(a[0, 1], a[1, 0], c[0, 0], c[1, 1])
}
