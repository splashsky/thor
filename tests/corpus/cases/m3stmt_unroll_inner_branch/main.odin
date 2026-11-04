package m3stmt_unroll_inner_branch

main :: proc() {
	outer: for {
		#unroll for c in "a" {
			for {
				break
			}
			switch {
			case:
				break
			}
			break outer
		}
	}
}
