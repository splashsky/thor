package m3stmt_labeled_defer_unreachable

main :: proc() {
	outer: for {
		defer {
			break outer
			_ = 1
		}
	}
}
