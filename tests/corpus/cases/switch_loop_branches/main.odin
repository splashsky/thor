package main

import "core:fmt"

main :: proc() {
	for i := 0; i < 3; i += 1 {
		switch i {
		case 0:
			defer fmt.println("leave", i)
			continue
		case 1:
			defer fmt.println("leave", i)
			break
		case:
			fmt.println("body", i)
		}
		fmt.println("after", i)
	}
}
