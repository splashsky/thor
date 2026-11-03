package m3stmt_return_in_defer

main :: proc() {
	defer {
		return
	}
}
