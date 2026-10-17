package main

f :: proc(b: [3]int) {
	_: for x in b {
		_ = x
	}
}

main :: proc() {
}
