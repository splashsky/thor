package p

check :: proc(x: int) -> int {
	switch x {
	case 1: {fallthrough}
	case 2: fallthrough
	case: fallthrough
	}
}

main :: proc() {}
