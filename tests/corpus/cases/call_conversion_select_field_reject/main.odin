package main

S :: struct{v: int}

mk :: proc(x: string) -> S {
	_ = x
	return {1}
}

main :: proc() {
	y := mk(1).zzz
	_ = y
}
