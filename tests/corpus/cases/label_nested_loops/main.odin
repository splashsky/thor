package main

import "core:fmt"

main :: proc() {
	outer: for i := 0; i < 3; i += 1 {
		inner: for j := 0; j < 2; j += 1 {
			fmt.println(i, j)
			if i == 0 do continue outer
			if i == 1 do break inner
			break outer
		}
		fmt.println("tail", i)
	}
	fmt.println("done")
}
