package main

foreign {
	@(require_results) value :: proc "c" () -> int ---
}

main :: proc() { (value()) }
