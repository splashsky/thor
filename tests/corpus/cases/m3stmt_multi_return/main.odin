package m3stmt_multi_return

pair :: proc() -> (int, int) {
	return 1, 2
}

main :: proc() {
	_, _ = pair()
}
