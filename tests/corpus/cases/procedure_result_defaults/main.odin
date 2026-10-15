package main

import "core:fmt"

values :: proc() -> (value: int = 7, ok: bool = true) {
	return
}

main :: proc() {
	value, ok := values()
	fmt.println(value, ok)
	identity: proc(int) -> int = proc(value: int) -> int {return value}
	fmt.println(identity(9))
}
