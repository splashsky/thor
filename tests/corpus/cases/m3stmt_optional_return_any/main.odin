package m3stmt_optional_return_any

single :: proc() -> any {
	false or_return
	return true
}

named :: proc(ok: b32) -> (value: int, failure: any) {
	ok or_return
	return
}

main :: proc() {}
