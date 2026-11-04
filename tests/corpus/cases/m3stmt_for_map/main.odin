package p

iterate :: proc(values: map[int]bool) {
	for key, value in values {
		_ = key + 1
		if value {}
	}
	for key in (values) {_ = key + 1}
	for _, value in values {if value {}}
}

main :: proc() {}
