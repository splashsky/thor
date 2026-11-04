package m3stmt_for_array_large

iterate :: proc(values: [1][32769]i64) {
	for value in values {
		_ = value
	}
}

main :: proc() {
	iterate([1][32769]i64{})
}
