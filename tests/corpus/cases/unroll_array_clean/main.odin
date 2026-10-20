package main

main :: proc() {
	s := [3]int{1, 2, 3}
	#unroll for x in s {
		_ = x
	}
}
