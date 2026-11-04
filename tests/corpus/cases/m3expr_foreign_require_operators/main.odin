package main

foreign {
	@(require_results) value :: proc "c" () -> int ---
}

main :: proc() {
	_ = value() + 1
	_ = 1 + (value())
	_ = -(value())
	if value() > 0 {}
}
