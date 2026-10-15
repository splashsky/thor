#+feature using-stmt
package main

import "core:fmt"

Point :: struct {x, y: int}

main :: proc() {
	point := Point{3, 4}
	using point
	fmt.println(x, y)
	using other := struct {z: int}{5}
	fmt.println(z, other.z)
}
