package main

f :: proc() {
	x := 0
	defer {
		return
	}
	_ = x
}

main :: proc() {
}
