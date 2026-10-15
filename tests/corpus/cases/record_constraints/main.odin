package main

import "core:fmt"

Sized :: struct(T: typeid, N: int = 2)
where N > 0, N < 4
{values: [N]T}
Choice :: union(T: typeid) where T == int {T, string}

main :: proc() {
	a := Sized(int){{3, 4}}
	c: Choice(int) = 5
	v, ok := c.(int)
	fmt.println(a.values[1], v, ok)
}
