package m3stmt_optional_tuple_exit

pair :: proc "contextless" () -> (int, bool) { return 1, true }

check :: proc() -> bool {
	value := pair() or_return
	_ = value
	pair() or_return
	return true
}

main :: proc() {
	for {
		value := pair() or_break
		_ = value
		pair() or_continue
		break
	}
}
