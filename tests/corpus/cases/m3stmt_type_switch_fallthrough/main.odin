package p

main :: proc() {
	_ = proc(x: union {proc(), proc() -> proc()}) {
		switch v in x {
		case proc(): fallthrough
		case proc() -> proc(): _ = v
		}
	}
	_ = proc(x: union {proc(), proc() -> proc()}) -> proc() {
		switch v in x {
		case proc(): fallthrough
		case proc() -> proc(): _ = v; return proc() {}
		}
	}
}
