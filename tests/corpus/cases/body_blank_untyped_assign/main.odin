package main

f :: proc() -> int {
	_ = 1
	return 1
}

main :: proc() {
	_ = f()
}
