package p

main :: proc() {
	switch 1 {
	case 1: {fallthrough}
	case 2: fallthrough; ;
	case: _ = 1
	}
}
