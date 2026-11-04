package main

f :: proc "contextless" (n: int, items: ..int) -> int {return n}
g :: proc "contextless" () -> (int, int, int) {return 1, 2, 3}
never :: proc "contextless" (items: ..int) -> ! {for {}}
never_caller :: proc "contextless" () -> ! {never()}
wrapped_never_caller :: proc "contextless" () -> ! {(never)()}

main :: proc() {
	s := []int{1, 2}
	_ = f(1)
	_ = (f)((1))
	_ = f(1, 2, 3)
	_ = (f)((1), (2), (3))
	_ = f(1, ..s)
	_ = (f)((1), ..(s))
	_ = f(n = 1, items = s)
	_ = (f)(items = (s), n = (1))
	_ = f(g())
	_ = (f)((g()))
}
