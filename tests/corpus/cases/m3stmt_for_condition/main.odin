package m3stmt_for_condition

main :: proc() {
	flag := 1 < 2
	for flag {
		_ = flag
	}
}
