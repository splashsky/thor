package m3stmt_optional_branch_defer

main :: proc() {
	defer (1 == 1) or_break
}
