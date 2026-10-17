package main

f :: proc(x: int) {
	switch v in x {
	case int:
		_ = v
	}
}

main :: proc() {
}
