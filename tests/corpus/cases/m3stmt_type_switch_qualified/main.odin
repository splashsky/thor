package p

import q "other"

check :: proc(x: union {int, bool}) {
	#partial switch v in x {
	case q.B: _ = v
	}
}

main :: proc() {}
