package main

import "core:fmt"

value :: proc($N: int) -> int {return 10}
concrete :: proc(x: int) -> int {return 20}
generic :: proc(x: $T) -> int {return 30}
choose :: proc{value, concrete, generic}
slice :: proc(x: $T/[]$E) -> int {return 40}
choose_slice :: proc{generic, slice}

main :: proc() {
	x := 2
	fmt.println(choose(2), choose(x), choose(f32(1)), choose_slice([]int{1}))
}
