package main

import "core:fmt"

main :: proc() {
	switch 1 {
	case 1:
		defer fmt.println("leave one")
		fmt.println("one")
		fallthrough
	case 2:
		defer fmt.println("leave two")
		fmt.println("two")
	case:
		fmt.println("default")
	}
	switch 1 {
	case 1:
		fmt.println("last")
		fallthrough
	}
	fmt.println("done")
}
