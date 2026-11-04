package p

check_union :: proc(x: ^union {int, bool}) {
	#partial switch &v in x {
	case int: v = 1
	}
	#partial switch &v in (x) {
	case int, bool: v = v
	}
}

check_any :: proc(x: any) {
	switch &v in x {
	case int: v = 1
	}
	switch &v in (x) {
	case int, bool: v = v
	case: v = v
	}
}

main :: proc() {}
