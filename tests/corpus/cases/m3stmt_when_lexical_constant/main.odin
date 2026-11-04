package m3stmt_when_lexical_constant

main :: proc() {
	selected :: 1 == 1
	when selected {
		value := 2
		_ = value
	} else {
		value := 3
		_ = value
	}
}
