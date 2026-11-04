package p

E :: enum {A, B}

check :: proc(x: E) {
	switch x {
	case .A:
	}
}

main :: proc() {}
