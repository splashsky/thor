package main

f :: proc "contextless" (first, second: int) {}

main :: proc() {
	f(first = 1, 2)
	(f)(first = 1, (2))
	f(unknown = missing, unresolved)
	f(first = missing, 1, 2)
	f(first = missing, ..unresolved)
}
