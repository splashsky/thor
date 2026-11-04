package main

f :: proc(a: string, b: cstring) {
	_ = clamp((a), (b), (a))
}

main :: proc() {}
