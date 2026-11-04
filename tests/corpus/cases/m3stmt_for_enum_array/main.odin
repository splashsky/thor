package p

E :: enum {A, B}
Sparse :: enum {A = 1, B = 4}

iterate :: proc(values: [E]int, sparse: #sparse[Sparse]int) {
	for value, index in values {_ = value + 1; _ = index == .A}
	#reverse for value, index in (sparse) do _, _ = value, index
}

main :: proc() {}
