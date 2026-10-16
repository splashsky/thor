package main

import "core:fmt"

M :: matrix[(2
),
2]f64
S :: bit_set[0..<8;
u16]
B :: bit_field u8
{value: u8 |
3
}

main :: proc() {
	m := M{1, 2, 3, 4}
	s := S{2}
	b := B{value = 5}
	fmt.println(m[1, 1], 2 in s, b.value)
}
