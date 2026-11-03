package m3stmt_return_block

answer :: proc() -> int {
	_ = 1
	return 2
}

main :: proc() {
	_ = answer()
}
