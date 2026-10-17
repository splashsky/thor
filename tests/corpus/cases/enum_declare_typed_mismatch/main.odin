package main

C :: enum {Red, Green, Blue}

f :: proc() {
	y: u8 = 1
	x: C = y
	_ = x
}

main :: proc() {
}
