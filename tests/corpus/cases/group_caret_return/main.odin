package main

f :: proc() -> int {
	return ^int
}

main :: proc() {
	_ = f()
}
