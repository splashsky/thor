package p

check :: proc(x: any) {
	switch v in x {
	case int: _ = v + 1
	case bool: _ = !v
	case: _ = v
	}
	switch v in x {
	case int, bool: _ = v
	}
}

main :: proc() {}
