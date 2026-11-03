package main

choose :: proc(x: u8) -> u8 {
	return min(x, 256)
}

main :: proc() {}
