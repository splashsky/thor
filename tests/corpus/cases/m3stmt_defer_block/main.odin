package m3stmt_defer_block

main :: proc() {
	defer {
		_ = 1
	}
}
