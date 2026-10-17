package main

f :: proc(b: [3]int) {
	for x in b {
		break nowhere
	}
}

main :: proc() {
}
