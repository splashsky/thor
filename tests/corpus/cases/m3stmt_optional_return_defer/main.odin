package m3stmt_optional_return_defer

with_result :: proc() -> bool {
	defer (1 == 1) or_return
	return true
}

without_result :: proc() {
	defer (1 == 1) or_return
}

main :: proc() {}
