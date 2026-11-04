package m3stmt_unroll_branch_boundary

main :: proc() {
	for {
		#unroll for c in "a" {
			break
		}
	}
}
