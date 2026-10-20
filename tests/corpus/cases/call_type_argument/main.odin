package main
S :: struct {x: int}
f :: proc(v: S) {}
main :: proc() {
	f(S)
}
