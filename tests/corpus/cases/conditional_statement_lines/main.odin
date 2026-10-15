package main

import "core:fmt"

main :: proc() {
	if false
	{fmt.println("first")}
	else if true
	{fmt.println("second")}
	else {fmt.println("third")}
	when true
	{fmt.println("selected")}
}
