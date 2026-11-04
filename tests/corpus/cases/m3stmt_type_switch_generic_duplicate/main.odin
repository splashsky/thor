package p

Box :: struct($T: typeid) {value: T}
Choice :: union {Box(int), bool}

check :: proc(x: Choice) {
	#partial switch value in x {
	case Box(int): _ = value
	case Box(int): _ = value
	}
}
