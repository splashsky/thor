package m3stmt_body_defer_return_empty

main :: proc() {
	defer {
		;
		return;
	}
}
