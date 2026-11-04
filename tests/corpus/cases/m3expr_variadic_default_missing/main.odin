package main

f :: proc "contextless" (n: int = 5, b: int, items: ..int) {}

main :: proc() {
	f()
	(f)()
}
