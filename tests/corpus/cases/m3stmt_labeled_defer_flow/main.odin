package m3stmt_labeled_defer_flow

main :: proc() {
	_ = proc() -> proc() {
		outer: for {
			defer break outer
		}
	}
}
