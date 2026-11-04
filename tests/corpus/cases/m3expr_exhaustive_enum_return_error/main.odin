package p

E :: enum { A, B }
f :: proc(e: E) -> int {
	switch e {
	case .A: return 1
	case .B: return 2
	}
}
