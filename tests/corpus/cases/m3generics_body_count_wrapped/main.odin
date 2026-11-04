package main

f :: (proc(x: [($N)]($T)) -> (int) {return (N)})
main :: proc() {a: [3]int; _ = (f)((a))}
