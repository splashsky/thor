package m3stmt_when_constants

main :: proc() {
	_ = value
	when 1 == 1 {
		value :: 42
	} else {
		unused :: missing
	}
}
