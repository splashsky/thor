package main

values: [1]int
outer :: (proc() #no_bounds_check {
	inner :: (proc() { _ = (values)[(2)] })
	(inner)()
})

main :: proc() {}
