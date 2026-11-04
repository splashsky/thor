package m3stmt_optional_exit_wrapped_value_error

pair :: proc "contextless" () -> (int, bool) { return 1, true }

main :: proc() {
	for {
		+(pair() or_break)
		break
	}
}
