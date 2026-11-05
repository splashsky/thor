package main

Item :: (struct {delta: (int), cutoff: (string)})
value :: ((Item{cutoff = ("five"), delta = (7)}))
#assert((value.delta == (7)) && (value.cutoff == ("five")))
main :: proc() {}
