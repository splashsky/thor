package main
S :: struct{x:int, y:u8}
T :: #soa[2]#soa[3]S
U :: #soa[2]#soa[]S
#assert(size_of(T)==56)
#assert(size_of(U)==48)
#assert(offset_of(T, y)==48)
#assert(offset_of(U, y)==16)
main :: proc() {}
