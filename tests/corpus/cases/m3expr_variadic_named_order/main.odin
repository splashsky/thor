package main

f :: proc "contextless" (n: int, items: ..int) {}

main :: proc() {
	s := []int{1}
	f(n = 1, ..s)
	(f)(n = (1), ..(s))
}
