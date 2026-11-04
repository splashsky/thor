package main

f :: (proc(a: (map[($K)](^[($N)]($T)))) -> int {return N})
main :: proc() {a: map[int]^[3]i32; _ = f((a))}
