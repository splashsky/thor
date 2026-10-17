package main

f :: proc(b: [3]int) {
	bl: for x in b {
		_ = x
	}
	bl: for y in b {
		_ = y
	}
}

main :: proc() {
}
