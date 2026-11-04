package p

E :: enum {A, B}

iterate :: proc(array: ^[2]int, slice: ^[]int, values: ^map[int]bool, set: ^bit_set[E], text: ^string, enumerated: ^[E]int) {
	for value, index in array {_, _ = value, index}
	for value, index in (slice) {_, _ = value, index}
	for key, value in values {_, _ = key, value}
	for value in set {_ = value}
	for value, index in text {_, _ = value, index}
	for value, index in enumerated {_, _ = value, index}
}

main :: proc() {}
