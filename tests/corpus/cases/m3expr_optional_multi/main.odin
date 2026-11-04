package main

values :: proc(ok: bool) -> (int, int, bool) {return 12, 34, ok}

compute :: proc(ok: bool) -> (first: int, second: int, status: bool) {
	first, second = values(ok) or_return
	return first, second, true
}

compute_wrapped :: proc(ok: bool) -> (first: int, second: int, status: bool) {
	first, second = ((values(ok))) or_return
	return first, second, true
}

main :: proc() {
	a, b, ok := compute(true)
	assert(a == 12 && b == 34 && ok)
	a, b, ok = compute(false)
	assert(a == 0 && b == 0 && !ok)
	a, b, ok = compute_wrapped(true)
	assert(a == 12 && b == 34 && ok)
	a, b, ok = compute_wrapped(false)
	assert(a == 0 && b == 0 && !ok)
}