package p

E :: enum {A, B, C}
S :: bit_set[E]

iterate :: proc(values: S, numbers: bit_set[1..<4]) {
	for value in values {_ = value == .A}
	#reverse for value in (values) {_ = value}
	for value in numbers {_ = value + 1}
}

main :: proc() {}
