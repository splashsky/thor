package main

Pair :: (struct {x, y: (i32)})
numbers := (([?]f64{(1.25), (2.5), (5.0)}))
source: (i32)
pair: (Pair) = ((Pair{(source), (2)}))
copy := ((pair))
boxed: (any) = ((copy))
pointer: (^(i32)) = ((nil))
#assert((size_of((type_of((numbers))))) == (24))
#assert((type_of((pair))) == (Pair))
#assert((type_of((copy))) == (Pair))
#assert((type_of((boxed))) == (any))
#assert((type_of((pointer))) == (^(i32)))
main :: proc() {}
