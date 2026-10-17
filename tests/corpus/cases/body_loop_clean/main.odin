package main

main :: proc() {
	for i := 0; i < 3; i += 1 {
		_ = i
	}
	for c in "hi" {
		_ = c
	}
	for {
		break
	}
}
