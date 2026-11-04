package main

foreign {
	@(require_results) value :: proc "c" () -> int ---
}

main :: proc() {
	values: [3]int
	_ = values[value()]
	_ = values[(value()):]
	_ = cast(i64)(value())
}
