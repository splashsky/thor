package m3stmt_for_header_conditions

probe :: proc() {
	for ; 1; _ = 1 {break}
	for ; (1); _ = 1 {break}
}

main :: proc() {}
