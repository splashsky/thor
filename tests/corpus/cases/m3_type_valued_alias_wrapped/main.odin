package main
Convention :: (type_of((ODIN_DEFAULT_CALLING_CONVENTION)))
N: int : 1
Integer :: (type_of((N)))
#assert(Convention == (type_of(ODIN_DEFAULT_CALLING_CONVENTION)))
#assert(Integer == (int))
main :: proc() {}
