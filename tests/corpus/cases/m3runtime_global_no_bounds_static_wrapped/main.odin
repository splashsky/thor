package main

values: [1]int
use :: (proc() {
	_ = (values)[(2)]
})

main :: proc() {}
