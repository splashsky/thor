package main

Value :: union {int, string}

f :: proc(u: Value) {
	switch v in u {
	case int:
		_ = v
	case f32:
		_ = v
	case string:
		_ = v
	}
}

main :: proc() {
}
