package main

f :: proc() -> (int, bool) {
	return 1, true
}

main :: proc() {
	#unroll for x in f() {
		_ = x
	}
}
