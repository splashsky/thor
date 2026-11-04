package main

f :: proc(a: i32) {
	_ = min((a), (1.2))
	_ = max((1.2), (a))
	_ = clamp((a), (1.2), (4))
}

main :: proc() {}
