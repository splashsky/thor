package main

main :: proc() {
	s := bit_set[0..<3]{1}
	for y, z in s {
		_, _ = y, z
	}
}
