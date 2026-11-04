package p

main :: proc() {
	fallthrough
	switch 1 {
	case: fallthrough; _ = 1
	}
}
