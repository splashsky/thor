package main

f :: proc() -> (v: int, ok: bool) {
	_ = 1
}

main :: proc() {
	_, _ = f()
}
