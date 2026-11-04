package p

Color :: enum {Red, Green, Blue}

check :: proc(color: Color) {
	#partial switch color {
	case .Red:
	case:
	}
}

main :: proc() {}
