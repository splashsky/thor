package main

import "core:fmt"

Fields :: struct {int, int}

value :: proc(name: string, n: int) -> int {
	fmt.println(name)
	return n
}

main :: proc() {
	a := Fields{value("first", 3), value("second", 4)}
	fmt.println(a)
}
