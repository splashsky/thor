package main

f :: proc "contextless" (a, b: int) {}
empty :: proc "contextless" () {}
g :: proc "contextless" (a: int) -> int {return a}

main :: proc() {
	f(a = 1, b = 2, c = 3)
	(f)(a = (1), b = (2), c = (3))
	f(a = 1, b = 2, a = 3)
	(f)(a = (1), b = (2), a = (3))
	f(a = 1, a = 2)
	f(a = 1, c = 1, d = 2)
	f(a = 1, a = true, b = 2)
	f(a = 1, _ = 1)
	empty(z = 3)
	(empty)(z = (3))
	result: string = g(a = 1, a = 2)
	_ = result
}
