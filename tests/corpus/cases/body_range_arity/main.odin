package main

f :: proc(a: [3]int) {
	for x, y, z in a {
		_, _, _ = x, y, z
	}
}

main :: proc() {
}
