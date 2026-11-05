package main

value :: ((cstring16(("A\u03a9\U0001f642"))))
#assert((len((value))) == (4))
#assert((size_of((type_of((value))))) == (4))
main :: proc() {}
