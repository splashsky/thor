package main
A :: (42)
E :: (enum (i32) { A = (-1), B = ((A)), C = ((B)), D })
#assert(((E.B) == (E.A)) && ((E.C) == (E.A)) && ((int)((E.D)) == (0)))
main :: proc() {}
