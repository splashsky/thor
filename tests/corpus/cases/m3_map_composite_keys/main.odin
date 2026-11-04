package main

main :: proc() {
	a: map[enum u8 {X, Y}]int
	b: map[(enum u8 {X, Y})]int
	c: map[struct {x: i32}]int
	d: map[(struct {x: i32})]int
	e: map[bit_field u8 {x: u8 | 1}]int
	f: map[(bit_field u8 {x: u8 | 1})]int
	g: map[[2]i32]int
	h: map[([2]i32)]int
	i: map[union {i32, string}]int
	j: map[(union {i32, string})]int
	_, _, _, _, _, _, _, _, _, _ = a, b, c, d, e, f, g, h, i, j
}
