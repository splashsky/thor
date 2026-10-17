package main

f :: proc(b: [3]int) {
	outer: for x in b {
		defer {
			break outer
		}
		_ = x
	}
}

main :: proc() {
}
