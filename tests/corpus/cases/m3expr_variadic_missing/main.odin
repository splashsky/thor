package main

f :: proc "contextless" (n: int, items: ..int) {}

main :: proc() {
	s := []int{}
	f()
	(f)()
	f(items = s)
	(f)(items = (s))
}
