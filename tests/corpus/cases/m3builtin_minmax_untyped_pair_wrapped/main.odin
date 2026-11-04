package main

num :: 1
text :: "s"

main :: proc() {
	a: i8 = 0
	_ = min((num), (text), a)
	_ = max((text), (num), a)
	_ = clamp((num), (text), a)
	_ = min((0), (text), a)
}
