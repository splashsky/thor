package main

f :: proc(b: [3]int) {
	outer := 2
	_ = outer
	for x in b {
		break outer
	}
}

main :: proc() {
}
