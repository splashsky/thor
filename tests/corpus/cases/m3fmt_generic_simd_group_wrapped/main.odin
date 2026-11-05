package main

simd_proc :: proc(x: (#simd[($N)]($T))) {}
soa_proc :: proc(x: (#soa[($N)]($T))) {}
G :: proc{simd_proc, soa_proc}
main :: proc() {}
