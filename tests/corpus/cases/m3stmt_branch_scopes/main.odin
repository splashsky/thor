package m3stmt_branch_scopes

probe :: proc() {
	for {break}
	for {continue}
	for {switch {case: break}; break}
	for {switch {case: continue}}
	defer for {break}
}

probe_type :: proc(x: any) {
	switch value in x {
	case int: for {break}; _ = value
	case:
	}
}

main :: proc() {}
