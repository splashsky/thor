package m3stmt_return_named

answer :: proc() -> (value: int) {
	return
}

main :: proc() {
	_ = answer()
}
