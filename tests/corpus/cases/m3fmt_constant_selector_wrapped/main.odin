package main
S :: (struct {x: (u8), y: (int)})
Outer :: (struct {using inner: (S)})
promoted :: (((Outer{({(3), (5)})}).y))
n :: (size_of(((S{}).x)))
m :: (size_of(((S{(3), (5)}).y)))
v :: (((S{(3), (5)}).x))
#assert(((n) == (1)) && ((m) == (size_of((int)))) && ((v) == (3)) && ((promoted) == (5)))
main :: proc() {}
