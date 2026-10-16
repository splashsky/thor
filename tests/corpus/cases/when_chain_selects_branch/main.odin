package main

import "core:fmt"

when false {
	pick :: 1
} else when true {
	pick :: 2
} else {
	pick :: 3
}

main :: proc() {
	fmt.println(pick)
}
