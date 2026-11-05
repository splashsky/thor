package main

values: [1]int
use :: (proc() #bounds_check {
	_ = (values)[(2)]
})

main :: proc() {}
