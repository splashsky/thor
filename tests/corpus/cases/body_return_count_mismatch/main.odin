package main

f :: proc() -> int {
	return 1, 2
}

main :: proc() {
	_ = f()
}
