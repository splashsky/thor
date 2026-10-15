package main

import "core:fmt"

main :: proc() {
	value := (1
		+ 2
	)
	flag := !
		false
	fmt.println(value, flag)
}
