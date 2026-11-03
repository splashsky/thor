package m3stmt_return_value

answer :: proc() -> int {
	return 1
}

main :: proc() {
	_ = answer()
}
