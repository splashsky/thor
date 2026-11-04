package p

check_any :: proc(x: any) {
	switch v in x {
	case nil: _ = v
	case int: _ = v + 1
	}
}

check_union :: proc(x: union {int, bool}) {
	#partial switch v in x {
	case nil, int: _ = v
	}
}

main :: proc() {}
