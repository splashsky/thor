package main

foreign {
	fallback :: proc "c" () -> int ---
}

pair :: proc() -> (int, bool) { return 1, false }

main :: proc() {
	_ = pair() or_else fallback()
	_ = (pair()) or_else ((fallback)())
}
