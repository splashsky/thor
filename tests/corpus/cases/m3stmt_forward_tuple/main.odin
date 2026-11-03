package m3stmt_forward_tuple

pair :: proc "contextless" () -> (int, int) {
	return 1, 2
}

forward :: proc "contextless" () -> (int, int) {
	return pair()
}

main :: proc() {
	_, _ = forward()
}
