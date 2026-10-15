package main

import "core:fmt"

run :: proc() -> int {
	value := 1
	defer fmt.println("deferred", value)
	defer {value += 10; fmt.println("block", value)}
	{defer fmt.println("inner", value); value = 2}
	fmt.println("body", value)
	return value
}

main :: proc() {
	fmt.println("result", run())
}
