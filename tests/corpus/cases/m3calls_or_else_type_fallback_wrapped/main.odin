package main

result :: proc() -> (int, bool) { return 1, true }
main :: proc() {
	_ = ((result()) or_else (int))
}
