package m3stmt_labeled_flow

main :: proc() {
	outer: for {
		for {
			break outer
		}
	}
	outer_block: {
		break outer_block
	}
}
