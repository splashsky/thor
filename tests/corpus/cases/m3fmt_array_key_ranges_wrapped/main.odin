package main

values :: (([8]u8{(4)..<(8) = (2), (0) = (0), (1)..=(3) = (1)}))
table := (([8]u8{(0) = (0), (1)..=(3) = (1), (4)..<(8) = (2)}))
#assert((size_of((type_of((values))))) == (8))
#assert((size_of((type_of((table))))) == (8))
main :: proc() {}
