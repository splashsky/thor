package m3stmt_when_constants_wrapped

main :: proc() {
	_ = (value)
	when (1 == 1) {
		value :: (42)
	} else {
		unused :: (missing)
	}
}
