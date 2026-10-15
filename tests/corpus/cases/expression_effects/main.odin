package main

import "core:fmt"

emit :: proc(value: int) -> int {
	fmt.println("effect", value)
	return value
}

maybe :: proc(ok: bool) -> (int, bool) {
	return 7, ok
}

main :: proc() {
	a := maybe(true) or_else emit(9)
	b := maybe(false) or_else emit(5)
	c := emit(1) if true else emit(2)
	d := true ? emit(3) : emit(4)
	fmt.println(a, b, c, d)
}
