package main

import "core:fmt"

main :: proc() {
	when true {selected :: 7} else when false {selected :: 9} else {selected :: 11}
	when true do injected :: 8
	fmt.println(selected, injected)
	when false {missing_symbol()} else {fmt.println("selected")}
}
