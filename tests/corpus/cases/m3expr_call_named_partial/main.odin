package main

f :: proc "contextless" (a, b, c: int) {}

main :: proc() {
	f(c = 3)
	(f)(c = (3))
	f(b = 2, a = 1)
	(f)(b = (2), a = (1))
	f(1, c = 3)
	(f)((1), c = (3))
}
