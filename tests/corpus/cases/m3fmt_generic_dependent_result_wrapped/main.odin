package main
import "base:intrinsics"

f :: proc "contextless" (v: ($T/#simd[($N)]($E))) -> (type_of((intrinsics.simd_to_bits(((T{})))))) {return}
deferred :: proc(v: ($T)) -> (type_of((unknown(((T{})))))) {return}
count_result :: proc(v: [($N)](int)) -> (type_of((unknown((N))))) {return}
main :: proc() {}
