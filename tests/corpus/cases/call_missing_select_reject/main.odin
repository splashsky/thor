package main

S :: struct{v: int}

mk :: proc(x: int) -> S {
	_ = x
	return {1}
}

main :: proc() {
	y := mk().zzz
	_ = y
}
