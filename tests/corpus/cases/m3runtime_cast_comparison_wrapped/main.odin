package main

convert :: (proc "contextless" (value: (uintptr)) -> (uintptr) {
	return ((value) | (uintptr)(((value) == (0))))
})
main :: proc() {assert(((convert)((0))) == (1))}
