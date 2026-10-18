package main

two :: proc(x: int) -> (int, bool) {
	return x, true
}

f :: proc(s: string) {
	_ = s[two(1):two(2)]
}

main :: proc() {
}
