package p

check :: proc(x: union {int, bool}) {
	switch v in x {
	case (string): _ = v
	case int: _ = v
	}
}

main :: proc() {}
