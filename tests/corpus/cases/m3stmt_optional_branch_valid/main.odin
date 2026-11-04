package m3stmt_optional_branch_valid

main :: proc() {
	for {(1 == 1) or_break}
	for {(1 == 1) or_continue}
	switch {case: (1 == 1) or_break}
}
