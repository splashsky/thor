package main

values: [1]int
use :: (proc() #no_bounds_check {
	_ = (values)[(2)]
})

main :: proc() {}
