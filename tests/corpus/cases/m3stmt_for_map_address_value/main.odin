package p

f :: proc(values: map[int]bool) {
	for key, &value in values {
		value = !value
		_ = key
	}
}

main :: proc() {}
