package main
S :: struct(A: string, T: typeid) {x: T}
U :: union(A: string, T: typeid) {T}
#assert(S("a", int) == S(`a`, int))
#assert(S("a", int) != S("b", int))
#assert(U("a", int) == U(`a`, int))
#assert(U("a", int) != U("b", int))
main :: proc() {}
