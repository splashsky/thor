package main

Item :: (struct {delta: (int), cutoff: (string)})
values :: (([?]Item{({(0), ("")}), ({(1), ("5")})}))
keyed :: ((Item{cutoff = ("25"), delta = (2)}))
#assert((size_of((type_of((values))))) == (2) * (size_of((Item))))
main :: proc() {}
