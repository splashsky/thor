package m3exact_format_string

main :: proc() {
	x := int("a\n\x00λ\xFF\"")
	_ = x
}
