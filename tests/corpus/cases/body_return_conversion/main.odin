package main

f :: proc() -> int {
	return "s"
}

main :: proc() {
	_ = f()
}
