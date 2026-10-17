package main

f :: proc(a: int, b: [3]int) {
	outer: for x in b {
		switch a {
		case 1:
			break outer
		}
		_ = x
	}
}

main :: proc() {
}
