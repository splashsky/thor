package main

two :: proc(x: int) -> (int, bool) {
	return x, true
}

f :: proc(s: string) {
	_ = s[2:two(1)]
}

main :: proc() {
}
