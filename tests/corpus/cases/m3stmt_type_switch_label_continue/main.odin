package p

f :: proc(x: any) {
	outer: switch v in x {
	case:
		_ = v
		continue outer
	}
}

main :: proc() {}
