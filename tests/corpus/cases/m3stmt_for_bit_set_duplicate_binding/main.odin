package p

E :: enum {A, B}

iterate :: proc(values: bit_set[E]) {
	for value, value in values {_ = value}
}

main :: proc() {}
