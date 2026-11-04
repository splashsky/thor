package p

E :: enum { A, B, C }
f :: proc(e: E) {
	switch e {
	case .A, (.B):
	case .C:
	}
	switch e {
	case .A, .B, .C:
	case:
	}
}
