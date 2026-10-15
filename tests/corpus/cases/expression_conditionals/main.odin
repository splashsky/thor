package main

import "core:fmt"

main :: proc() {
	fmt.println(10 if false else 20 if true else 30)
	fmt.println(false ? 10 : true ? 20 : 30)
	fmt.println(10 when false else 20 when true else 30)
}
