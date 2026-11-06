package main
S :: (struct {x: (int)})
#assert((((S{}).x) == (0)))
main :: proc() {}
