package main

f :: proc() -> (int, bool) {
	return 1, true
}

main :: proc() {
	for i in 0..<3 {
		defer f() or_break
	}
}
