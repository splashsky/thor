package main

f :: proc "contextless" (a: ..int) -> int {return len(a)}
g :: proc "contextless" (n: int, a: ..int) -> int {return n}

main :: proc() {
	x := []int{}
	y := true
	_ = f(a = x, a = y)
	_ = (f)(a = (x), a = (y))
	_ = f(a = x, z = y)
	_ = (f)(a = (x), z = (y))
	_ = g(a = x, a = y)
	_ = (g)(a = (x), z = (y))
	bad: string = f(a = x, z = y)
	_ = bad
}
