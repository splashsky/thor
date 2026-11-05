package main

first :: proc(x: (#simd[($N)]($T))) {}
second :: proc(x: (#simd[($M)]($U))) {}
G :: proc{first, second}
main :: proc() {}
