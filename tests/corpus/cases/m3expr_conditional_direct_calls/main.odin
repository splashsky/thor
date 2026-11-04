package main

calls: int
fallback :: proc "contextless" () -> int {calls += 1; return 7}
pair :: proc "contextless" (ok: bool) -> (int, bool) {return 3, ok}

main :: proc() {
	assert((pair(false) or_else fallback()) == 7)
	assert(((pair(true)) or_else ((fallback()))) == 3)
	assert((fallback() if true else fallback()) == 7)
	assert((((fallback())) if false else ((fallback()))) == 7)
	assert(calls == 3)
}
