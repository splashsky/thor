package main

import "core:fmt"

Sized :: struct(T: typeid, N: int = 2) {values: [N]T}
Inferred :: struct(N := 3) {values: [N]int}

main :: proc() {
	a := Sized(int){{4, 5}}
	b := Sized(int, 3){{6, 7, 8}}
	c := Inferred(){{9, 10, 11}}
	fmt.println(len(a.values), a.values[1], len(b.values), b.values[2], len(c.values), c.values[2])
}
