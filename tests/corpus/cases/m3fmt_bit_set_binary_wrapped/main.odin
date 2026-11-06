package main

E :: enum {A, B, C, D}
S :: (bit_set[(E); (u8)])
A :: (S{(.A), (.C)})
B :: (S{(.B), (.C)})
Union :: ((A) + (B))
Difference :: ((A) - (B))
#assert((u8(Union)) == 7 && (u8(Difference)) == 1)
#assert((u8((A) & (B))) == 4 && (u8((A) | (B))) == 7 && (u8((A) ~ (B))) == 3 && (u8((A) &~ (B))) == 1)
#assert((A) < (Union) && (A) <= (Union) && (Union) > (A) && (Union) >= (A) && (A) != (B) && (A) == (A))
combine :: proc(a, b: S) -> S { return ((a) + (b)) }
main :: proc() {}
