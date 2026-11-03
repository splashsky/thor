package m3exact_format_complex

main :: proc() {
	x: complex32 = 0.5 + 1e100i
	_ = x
}
