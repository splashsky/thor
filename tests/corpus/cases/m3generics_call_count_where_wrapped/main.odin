package main

f :: (proc "contextless"(x: [($N)]($T)) -> (T) where (N < 3) {return (N)})
a: [2]int
b: [3]int
main :: proc() {_ = (f)((a)); _ = (f)((b))}
