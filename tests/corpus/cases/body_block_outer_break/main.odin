package main

f :: proc(b: [3]int) {
	outer: for x in b {
		exit: {
			break outer
		}
		_ = x
	}
}

main :: proc() {
}
