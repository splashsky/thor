package main

import "core:fmt"

twice :: proc(#any_int n: i32) -> i32 {
	return n * 2
}

main :: proc() {
	a: i8 = 7
	b: u16 = 9
	fmt.println(twice(a), twice(b))
}
