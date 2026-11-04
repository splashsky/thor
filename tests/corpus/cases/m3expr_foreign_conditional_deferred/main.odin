package main

foreign {
	finish :: proc "c" () ---
	@(deferred_none=finish) fallback :: proc "c" () -> int ---
}

pair :: proc() -> (int, bool) { return 1, false }

main :: proc() { _ = pair() or_else (fallback()) }
