package m3stmt_checking_when_constants

main :: proc() {
	_ = value
	#bounds_check when 1 == 1 {
		value :: 42
	}
}
