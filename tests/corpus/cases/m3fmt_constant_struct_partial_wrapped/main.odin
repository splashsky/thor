package main

Item :: (struct {delta: (int), cutoff: (string)})
value :: ((Item{delta = (7)}))
#assert((size_of((type_of((value))))) == (size_of((Item))))
main :: proc() {}
