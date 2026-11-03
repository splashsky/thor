package main

pair :: proc "contextless" () -> (first: int, second: bool) {
	return 1, true
}

accept :: proc "contextless" (value: int, flag: bool) -> int {
	_ = flag
	return value
}

use :: proc "contextless" () {
	a, b := pair()
	_, _ = a, b
	_ = accept(pair())
}
