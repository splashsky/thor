package main

A :: (1e-65536)
B :: (1.0e-65535)
#assert(((A) > (0)))
#assert(((2e-65536) == ((2)*(A))))
#assert(((5e-65536) == ((5)*(A))))
#assert(((B) == (1e-65535)))
#assert(((0.0e-65535) == (0)))
#assert(((f64)((A)) == (0)))

main :: proc() {}
