package p

check :: proc(x: union {int, bool, string}) {
	switch value in x {
	case int: _ = value
	case:
	}
}

main :: proc() {}
