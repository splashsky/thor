package p

check :: proc(x: union {int, bool}) {
	#partial switch v in x {
	case ^int: _ = v
	}
}

main :: proc() {}
