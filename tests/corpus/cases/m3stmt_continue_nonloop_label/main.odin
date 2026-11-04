package m3stmt_continue_nonloop_label

main :: proc() {
	outer: {
		continue outer
		_ = 1
	}
}
