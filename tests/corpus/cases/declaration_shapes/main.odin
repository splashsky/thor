package main

import io "core:fmt"

first, second :: 1, 2
zero: int
pair: [2]int = {3, 4}

main :: proc()
{
	io.println(first, second, zero, pair[0], pair[1])
}
