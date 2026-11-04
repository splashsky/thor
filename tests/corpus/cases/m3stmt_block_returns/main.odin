package m3stmt_block_returns

deferred :: proc() {
	defer {
		return missing()
		return
	}
}

unreachable :: proc() {
	return
	return
}

main :: proc() {}
