package main

g :: proc() -> (int, string) {
	return 1, "s"
}

main :: proc() {
	x := g() or_else 0
	_ = x
}
