package main

import "core:fmt"

Kind :: enum {A, B, C}
Flags :: bit_set[Kind; u8]
Numbers :: bit_set[0..<8; u16]

main :: proc() {
	a := Flags{.A, .C}
	b := Flags{.B, .C}
	n := Numbers{0, 2, 7}
	fmt.println(.A in a, .B in a, .C in (a & b), .B in (a | b), 7 in n, 1 in n)
}
