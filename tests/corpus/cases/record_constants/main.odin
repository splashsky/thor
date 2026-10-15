package main

import "core:fmt"

Grid :: struct(N, M: int, T: typeid) {values: [N][M]T}
Buffer :: struct($N: int, $T: typeid) {values: [N]T}

main :: proc() {
	a := Grid(2, 3, int){{{1, 2, 3}, {4, 5, 6}}}
	b := Buffer(2, int){{7, 8}}
	fmt.println(a.values[1][2], b.values[0])
}
