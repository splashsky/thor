package m3stmt_for_array

iterate :: proc(values: [3]int) {
	for value, index in values {
		_, _ = value, index
	}
	for _, index in values {
		_ = index
	}
	for values in values {
		_ = values
	}
	for value in values {
		for index in values {
			_, _ = value, index
		}
	}
}

main :: proc() {
	iterate([3]int{})
}
