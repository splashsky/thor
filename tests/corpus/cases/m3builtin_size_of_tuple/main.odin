package main

main :: proc() {
	_ = size_of(expand_values([2]int{1, 2}))
}
