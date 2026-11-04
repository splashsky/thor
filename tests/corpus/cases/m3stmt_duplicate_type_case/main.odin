package p

check :: proc(x: union {int, bool}) {
	#partial switch value in x {
	case (int):
	case ((int)):
	}
}

main :: proc() {}
