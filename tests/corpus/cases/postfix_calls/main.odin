package main

import "core:fmt"

emit :: proc(value: int) -> int {
	fmt.println("argument", value)
	return value
}

combine :: proc(first, second: int) -> int {
	return first * 10 + second
}

total :: proc(values: ..int) -> int {
	result := 0
	for value in values {result += value}
	return result
}

main :: proc() {
	values := [3]int{2, 3, 4}
	fmt.println(combine(second = emit(2), first = emit(1)))
	fmt.println(total(..values[:]), total(1, 2, 3))
}
