package main

import "core:fmt"

Packed :: struct #packed {a: int, b: int}
value :: proc(n: int) -> int {fmt.println(n); return n}

main :: proc() {
	x := Packed{b = value(2), a = value(1)}
	fmt.println(x.a, x.b)
}
