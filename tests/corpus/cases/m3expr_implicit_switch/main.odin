package p

E :: enum { A, B, C }
f :: proc(e: E) {
	#partial switch e {
	case (.A), .B:
	case:
	}
	#partial switch e {
	case .C:
	}
}
