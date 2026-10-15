package main

import "core:fmt"

main :: proc() {
	exit: switch 1 {
	case 1:
		defer fmt.println("leave switch")
		fmt.println("case")
		for {break exit}
	}
	input: union {int, string} = 7
	typed: switch value in input {
	case int:
		defer fmt.println("leave type")
		fmt.println(value)
		for {break typed}
	case string:
		fmt.println(value)
	}
	fmt.println("done")
}
