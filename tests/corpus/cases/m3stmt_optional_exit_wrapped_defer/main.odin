package m3stmt_optional_exit_wrapped_defer

main :: proc() {
	for {
		defer (1 == 1) or_break
		defer ((1 == 1) or_break)
	}
}
