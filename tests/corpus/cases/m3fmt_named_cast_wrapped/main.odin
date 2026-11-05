package main
Flag :: (distinct (b32))
Tiny :: (distinct (i8))
Real :: (distinct (f32))
flag :: ((Flag)((true)))
integer :: ((Tiny)((-42)))
real :: ((Real)((1.5)))
other :: (cast((Flag))(false))
#assert(((flag) == ((Flag)((true)))))
#assert(((integer) == ((Tiny)((-42)))))
main :: proc() {}
