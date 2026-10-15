package main

import "core:fmt"

main :: proc() {
	exit: {
		defer fmt.println("leave block")
		fmt.println("block")
		for {break exit}
	}
	fmt.println("after block")
	choice: if value := 1; value == 1 {
		defer fmt.println("leave if")
		fmt.println(value)
		for {break choice}
	} else {
		fmt.println("alternative")
	}
	fmt.println("after if")
}
