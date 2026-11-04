package p

check :: proc(x: int) -> int {
	switch x {
	case 1: if x == 1 {fallthrough}
	case: return 1
	}
}

main :: proc() {}
