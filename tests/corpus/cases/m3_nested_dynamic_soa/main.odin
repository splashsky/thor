package main
S :: struct{x:int}
T :: #soa[dynamic]#soa[dynamic]S
U :: #soa[dynamic]T
V :: #soa[]T
#assert(size_of(T)==64)
#assert(size_of(U)==88)
#assert(size_of(V)==64)
#assert(offset_of(T,allocator)==24)
#assert(offset_of(U,allocator)==24)
main :: proc() {t:T; #assert(size_of(t.allocator)==8)}
