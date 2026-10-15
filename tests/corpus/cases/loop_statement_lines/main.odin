package main

import "core:fmt"

main :: proc() {
	for i := 0;
	i < 2;
	i += 1
	{
		fmt.println(i)
	}
	for value in ([]int{3, 4})
	{
		fmt.println(value)
	}
}
