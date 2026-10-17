package main

C :: enum u8 {Red, Green = 4, Blue}

f :: proc() {
	x: C = C.Blue
	_ = x
}

main :: proc() {
}
