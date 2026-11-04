package main

foreign {
	@(require_results) value :: proc "c" () -> int ---
}

pair :: proc() -> (int, bool) { return 1, false }

main :: proc() {
	b := true
	_ = value() if b else 2
	_ = 2 if b else (value())
	_ = pair() or_else value()
}
