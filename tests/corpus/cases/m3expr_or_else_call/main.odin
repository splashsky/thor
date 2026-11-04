package main

calls: int

maybe :: proc "contextless" (ok: bool) -> (int, bool) {return 7, ok}
fallback :: proc "contextless" () -> int {calls += 1; return 42}
identity :: proc "contextless" (n: int) -> int {return n}

main :: proc() {
	assert((maybe(true) or_else fallback()) == 7)
	assert(calls == 0)
	assert(((maybe(false)) or_else (identity((fallback())))) == 42)
	assert(calls == 1)
}
