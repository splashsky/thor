package m3stmt_compound_zero

main :: proc() {
	value := 8
	value /= 0
	_ = value
}
