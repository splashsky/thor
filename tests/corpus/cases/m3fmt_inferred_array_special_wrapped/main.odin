package main

empty :: (([?]int{}))
keyed :: (([?]int{(3) = (7), (0) = (1)}))
#assert((len((empty))) == (0))
#assert((len((keyed))) == (4))
main :: proc() {}
