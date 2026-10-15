package main

import "core:fmt"

main :: proc() {
	again:
	for do break again; fmt.println("loop")
	choice: if true do break choice; fmt.println("if")
	exit: /* retain */
	{
		break exit
	}
	fmt.println("block")
}
