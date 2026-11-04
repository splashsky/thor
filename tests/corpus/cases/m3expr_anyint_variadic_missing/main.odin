package main

f :: proc "contextless" (#any_int n: int, items: ..int) {}

main :: proc() {
	f()
	(f)()
}
