package main

result :: proc() -> (int, bool) { return 1, true }
fallback :: proc() {}
main :: proc() {
	_ = ((result()) or_else (fallback()))
}
