package main

Name :: distinct string

f :: proc(a, b: string, c: Name, d: cstring) {
	_ = min((a), (b))
	_ = max((a), ("z"))
	_ = min(("a"), (b))
	_ = min((c), ("a"))
	_ = max((d), ("z"))
	_ = clamp((a), ("a"), ("z"))
}

main :: proc() {}
