package main

f :: proc "contextless" (a, b, c: int) {}
pair :: proc "contextless" () -> (int, int) {return 1, 2}

main :: proc() {
	f(1)
	(f)((1), 2)
	f(pair())
	(f)((pair()))
	f(1, pair())
	(f)((pair()), 3)
}
