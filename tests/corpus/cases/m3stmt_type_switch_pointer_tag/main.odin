package p

U :: union {int, bool}

check_union :: proc(x: ^U) {
	#partial switch v in x {
	case int: _ = v + 1
	case nil: z: U = v; _ = z
	}
}

check_any :: proc(x: ^any) {
	switch v in x {
	case bool: _ = !v
	case: z: any = v; _ = z
	}
}

main :: proc() {}
