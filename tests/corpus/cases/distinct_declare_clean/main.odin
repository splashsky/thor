package main

D :: distinct int
P :: distinct ^int
Value :: union {int, string}
W :: distinct Value

f :: proc() {
	x: D = 7
	p: P = nil
	w: W = 7
	v: W = nil
	_ = x
	_ = p
	_ = w
	_ = v
}

main :: proc() {
}
