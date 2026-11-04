package main

f :: proc(a: i32, b: i64) {
	_ = min((a), (1), (b))
	_ = max((1.0), (a), (b))
	_ = clamp((a), (1), (b))
}

main :: proc() {}
