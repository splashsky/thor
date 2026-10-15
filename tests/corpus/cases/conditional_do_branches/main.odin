package main

import "core:fmt"

main :: proc() {
	value := 0
	if true do if false do value = 1; else do value = 2; else do value = 3
	when true do value += 4
	fmt.println(value)
}
