package main

main :: proc() {
	foo :: proc(x: Bar) -> int {
		return x.n
	}
	Bar :: struct { n: int }
	b: Bar = {n = 1}
	_ = foo(b)
}
