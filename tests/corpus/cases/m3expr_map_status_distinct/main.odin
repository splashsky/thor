package main

Flag :: distinct bool

main :: proc() {
	m: map[string]int
	result: int
	ok: Flag
	result, ok = m["key"]
	_, _ = result, ok
}
