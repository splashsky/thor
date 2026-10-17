package main

withdefault :: proc(x: $T = 1) -> T {
	return x
}

main :: proc() {
	a := withdefault()
	_ = a
}
