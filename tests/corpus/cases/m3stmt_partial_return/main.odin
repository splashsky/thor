package p

f :: proc(x: $T) -> T {
	#partial switch x {
	case: return x
	}
}

main :: proc() {_ = f(1)}
