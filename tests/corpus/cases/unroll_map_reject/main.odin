package main

main :: proc() {
	m := map[int]int{}
	#unroll for x in m {
		_ = x
	}
}
