package p

Color :: enum {Red = 1, Crimson = 1, Green = 2}

check :: proc(color: Color) {
	switch color {
	case .Red, .Green:
	}
}

main :: proc() {}
