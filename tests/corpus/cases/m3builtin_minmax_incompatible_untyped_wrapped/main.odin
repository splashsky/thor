package main

bad :: "hello"
num :: 42

main :: proc() {
	a: i8 = 0
	s: string = ""
	_ = min(a, (bad))
	_ = max(s, (num))
	_ = clamp(a, (bad), 1)
}
