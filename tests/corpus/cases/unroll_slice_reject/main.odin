package main

main :: proc() {
	s := []int{1, 2}
	#unroll for x in s {
		_ = x
	}
}
