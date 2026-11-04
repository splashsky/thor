package m3stmt_body_defer_return_operand

main :: proc() {
	defer {
		return missing()
	}
}
