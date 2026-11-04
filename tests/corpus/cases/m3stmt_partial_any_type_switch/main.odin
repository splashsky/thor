package p

check :: proc(x: any) {
	#partial switch v in x {
	case int:
	case (int):
	}
}

main :: proc() {}
