package main

main :: proc() {
	x := 3
	bare := []int{1, x}
	wrapped: []int = {(x), 1}
	assert(len(bare) == 2 && bare[0] == 1 && bare[1] == 3)
	assert(len(wrapped) == 2 && wrapped[0] == 3 && wrapped[1] == 1)
}
