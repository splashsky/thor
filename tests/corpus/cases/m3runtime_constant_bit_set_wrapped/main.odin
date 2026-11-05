package main

E :: enum {First = -2, Second = 1, Third = 2}
S :: (bit_set[(E)])
Chosen :: (S{(.First), (.Second), (.Second)})
Empty :: (S{})
E2 :: enum {A = 3, B = 5}
B :: (bit_set[(E2); (u8)])
Backed :: (B{(.A), (.B)})
R :: (bit_set[(3)..=(5); (u8)])
Range :: (R{(3), (5)})

#assert((.First) in (Chosen) && (.Second) in (Chosen))
#assert((.Third) not_in (Chosen) && (.First) not_in (Empty))
#assert((u8(Backed)) == 40 && (u8(Range)) == 5)

main :: proc() {}
