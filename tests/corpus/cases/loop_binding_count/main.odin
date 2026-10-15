package main

main :: proc() {
	for a, b, c in ([]int{1}) {
		_ = a
		_ = b
	}
}
