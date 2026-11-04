package m3stmt_optional_return_unnamed

check :: proc(ok: bool) -> (int, bool) {
	ok or_return
	return 0, true
}

main :: proc() {}
