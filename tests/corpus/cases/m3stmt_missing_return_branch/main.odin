package m3stmt_missing_return_branch

probe :: proc(status: bool) -> int {
	for {
		status or_break
	}
}

main :: proc() {}
