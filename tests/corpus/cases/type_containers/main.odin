package main

import "core:fmt"

Distance :: distinct int

main :: proc() {
	value := 7
	pointer: ^int = &value
	array: [1 + 2]int = {3, 4, 5}
	multi: [^]int = raw_data(array[:])
	slice: []int = array[:]
	growing: [dynamic]int
	defer delete(growing)
	append(&growing, 8, 9)
	fixed: [dynamic; 4]int
	append(&fixed, 6, 7)
	table := make(map[string][]int)
	defer delete(table)
	table["x"] = slice
	distance: Distance = 11
	fmt.println(pointer^, multi[1], len(slice), growing[1], fixed[0], table["x"][2], int(distance))
}
