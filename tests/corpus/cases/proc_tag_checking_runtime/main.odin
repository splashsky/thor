package main

import "core:fmt"

V :: union {int, string}
calls: int

index :: proc() -> int {
	calls += 1
	return 0
}

checked :: proc(v: V, a: []int, i: int) -> int #bounds_check #type_assert {
	x := v.(int)
	return x + a[i]
}

unchecked :: proc(v: V, a: []int, i: int) -> int #no_bounds_check #no_type_assert {
	x := v.(int)
	return x + a[i]
}

main :: proc() {
	a := [1]int{3}
	x := checked(V(5), a[:], index())
	y := unchecked(V(7), a[:], index())
	fmt.println(x, y, calls)
}
