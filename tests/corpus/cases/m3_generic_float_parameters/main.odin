package main
S :: struct(A: f32, T: typeid) {x: T}
U :: union(A: f32, T: typeid) {T}
#assert(S(1.0, int) == S(1, int))
#assert(S(1.0, int) != S(1.5, int))
#assert(U(1.0, int) == U(1, int))
#assert(U(1.0, int) != U(1.5, int))
#assert(S(16777217.0, int) != S(16777216.0, int))
#assert(U(0.1, int) != U(f32(0.1), int))
main :: proc() {}
