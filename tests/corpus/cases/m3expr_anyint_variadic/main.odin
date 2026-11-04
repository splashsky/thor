package main

f :: proc "contextless" (#any_int n: int, items: ..int) -> int {return n}

main :: proc() {
	n := int(1)
	values := []int{2}
	_ = f(n)
	_ = (f)((n))
	_ = f(1, ..values)
	_ = (f)((1), ..(values))
	_ = f(n = n, items = values)
	_ = (f)(n = (n), items = (values))
}
