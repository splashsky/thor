package main

f :: proc "contextless" (#any_int a: int) -> int { return a }
g :: proc "contextless" (#any_int a: int, n: int) -> int { return a + n }

main :: proc() {
	_ = f(a = 1, unknown = 2)
	_ = (f)(a = 1, a = 2)
	_ = g(a = 1, unknown = 2)
	_ = f()
}
