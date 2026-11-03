package main

pair :: proc() -> (int, bool) { return 1, true }
main :: proc() {
	_ = pair() or_else 7
}
