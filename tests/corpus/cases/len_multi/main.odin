package main
pair :: proc() -> (int, int) {
	return 1, 2
}
main :: proc() {
	x := len(pair())
	_ = x
}
