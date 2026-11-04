package p

A :: distinct int
Alias :: A

check :: proc(x: union {int, bool}) {
	#partial switch v in x {
	case ^Alias: _ = v
	}
}

main :: proc() {}
