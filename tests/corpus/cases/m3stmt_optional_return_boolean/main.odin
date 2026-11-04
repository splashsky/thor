package m3stmt_optional_return_boolean

check :: proc() -> bool {
	(1 == 1) or_return
	return true
}

named :: proc(ok: b32) -> (value: int, success: bool) {
	ok or_return
	return
}

main :: proc() {}
