package p

E :: enum { A, B, C }
f :: proc(e: E) {
	switch e {
	case .A, (.B):
	case .C:
	}
	g :: proc(e: E) -> int {
		switch e {
		case .A, .B, .C:
		}
		return 7
	}
	switch e {
	case .A, .B, .C:
	case:
	}
}
