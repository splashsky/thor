package m3stmt_local_tuple_assignment

pair :: proc "contextless" () -> (int, int) {
	return 1, 2
}

main :: proc() {
	x := 0
	y := 0
	x, y = pair()
	x, _ = pair()
	_, y = pair()
	_, _ = x, y
}
