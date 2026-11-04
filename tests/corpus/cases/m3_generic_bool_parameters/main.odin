package main
S :: struct(B: bool, T: typeid) {x: T}
U :: union(B: bool, T: typeid) {T}
#assert(S(true, int) == S(!false, int))
#assert(S(true, int) != S(false, int))
#assert(U(true, int) == U(!false, int))
#assert(U(true, int) != U(false, int))
main :: proc() {}
