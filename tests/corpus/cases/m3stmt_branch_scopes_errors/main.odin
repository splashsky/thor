package m3stmt_branch_scopes_errors

probe :: proc() {
	break
	continue
	for {break; _ = 1}
	for {continue; _ = 1}
	for {defer break}
	for {defer {continue}}
}

main :: proc() {}
