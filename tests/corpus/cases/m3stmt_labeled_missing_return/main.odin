package m3stmt_labeled_missing_return

main :: proc() {
	_ = proc() -> proc() {
		outer: for {
			for {
				break outer
			}
		}
	}
}
