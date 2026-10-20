package main

main :: proc() {
	for c in "hi" {
		p := &c
		_ = p
	}
}
