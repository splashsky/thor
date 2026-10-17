package main

A :: 3
B :: A + 1

f :: proc() {
	x: u8 = B
	_ = x
}

main :: proc() {
}
