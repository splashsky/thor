package main

import "core:fmt"

generic :: proc(x: $T) -> T {return x}
concrete :: proc(x: int) -> int {return x}
group :: proc{generic, concrete}

main :: proc() {
	fmt.println(group(true))
}
