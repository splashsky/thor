package main

work :: proc() -> (v: int) {
	v = 1
	return
}

main :: proc() {
	_ = work()
}
