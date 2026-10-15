package main

import "core:fmt"

Array :: [2
]int

main :: proc() {
	value: (int
	) = 7
	pointer := (^
		int)(nil)
	array: Array
	fmt.println(value, pointer == nil, len(array))
}
