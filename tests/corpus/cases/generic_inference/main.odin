package main

import "core:fmt"

identity :: proc(value: $T) -> T {return value}

main :: proc() {
	fmt.println(identity(3), identity(1.5), identity("text"))
}
