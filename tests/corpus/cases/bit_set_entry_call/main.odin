package main

h :: proc() -> (int, int) {
	return 1, 2
}

main :: proc() {
	s := bit_set[0..<3]{h()}
	_ = s
}
