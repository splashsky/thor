package main

import "core:fmt"

Value :: union {int, string}

input :: proc() -> Value {
	fmt.println("input")
	return 7
}

show :: proc(input: Value) {
	switch value in input {
	case int:
		fmt.println(value + 1)
	case string:
		fmt.println(value)
	}
}

main :: proc() {
	switch value in input() {
	case int:
		fmt.println(value + 1)
	case string:
		fmt.println(value)
	}
	show("hello")
}
