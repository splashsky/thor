package main
import "base:intrinsics"

f :: #force_inline proc "contextless" (a, b: ($T/#simd[($N)]($E))) -> (T) where (intrinsics.type_is_integer((E))) {return a}
fixed_element :: proc(x: (#simd[($N)](i32))) {}
fixed_count :: proc(x: (#simd[(4)]($T))) {}
Alias :: ((f))
main :: proc() {}
