package p

check :: proc(x: union {int, bool}) {
	switch value in x {
	case int: _ = value + 1
	case bool: _ = !value
	}
	#partial switch value in x {
	case int: _ = value + 1
	case: _ = value
	}
}

main :: proc() {}
