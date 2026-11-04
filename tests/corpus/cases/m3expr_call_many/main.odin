package main

f :: proc(value: int) {}
pair :: proc() -> (int, int) { return 1, 2 }

main :: proc() {
	v: int
	w: bool
	f(v, w)
	(f)(v, w)
	f(v, pair())
}
