package main

fact :: proc(n: int) -> int {
	if n <= 1 {
		return 1
	}
	return n * fact(n - 1)
}

main :: proc() {
	_ = fact(5)
}
