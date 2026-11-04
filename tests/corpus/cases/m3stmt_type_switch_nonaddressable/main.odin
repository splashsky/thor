package p

check :: proc(x: union {int, bool}) {
	#partial switch &v in x {
	case int: v = 1
	}
}

main :: proc() {}
