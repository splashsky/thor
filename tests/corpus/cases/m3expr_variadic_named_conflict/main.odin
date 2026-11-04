package main

f :: proc "contextless" (n: int, items: ..int) -> int {return n}
h :: proc "contextless" (a: ..int) -> int {return len(a)}

main :: proc() {
	s := []int{}
	_ = f(1, 2, items = s)
	_ = (f)((1), (2), items = (s))
	_ = f(1, ..s, items = s)
	_ = (f)((1), ..(s), items = (s))
	_ = f(1, ..s, z = 1)
	_ = (f)((1), ..(s), n = (1))
	_ = h(1, a = s)
	_ = (h)((1), a = (s))
	_ = h(..s, a = s)
	_ = (h)(..(s), a = (s))
	_ = h(..s, a = s, a = s)
	_ = (h)(..(s), a = (s), a = (s))
	bad: string = f(1, 2, items = s)
	_ = bad
}
