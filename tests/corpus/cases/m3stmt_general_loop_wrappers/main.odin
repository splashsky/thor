package m3stmt_general_loop_wrappers

iterate :: proc(values: [2]int) {
	first := size_of(int)
	second := (size_of(int))
	_, _ = first, second
	for 1 == 1 {_ = 1}
	for (1 == 1) {_ = 1}
	for value in values {_ = value}
	for value in (values) {_ = value}
}

main :: proc() {}
