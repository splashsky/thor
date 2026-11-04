package m3stmt_optional_exit_wrapped

pair :: proc "contextless" () -> (int, bool) { return 1, true }

check :: proc() -> bool {
	pair() or_return
	(pair() or_return)
	return true
}

main :: proc() {
	for {
		(1 == 1) or_break
		((1 == 1) or_continue)
		(pair() or_break)
		((pair() or_continue))
		break
	}
}
