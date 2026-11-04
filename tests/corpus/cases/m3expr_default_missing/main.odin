package main

f :: proc "contextless" (n: int = 5, b: int) {}

main :: proc() {
	f()
	(f)()
}
