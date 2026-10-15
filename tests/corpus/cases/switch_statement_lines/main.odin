package main

import "core:fmt"

main :: proc() {
	switch value := 2;
	value
	{
	case 1,
	2:
		fmt.println(value)
	case:
		fmt.println("default")
	}
	switch value := 3; {
	case value == 3:
		fmt.println(value)
	}
}
