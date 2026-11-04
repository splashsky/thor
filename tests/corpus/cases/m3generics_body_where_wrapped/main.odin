package main

f :: (proc(x: ($T)) -> (T) where (T == int) {return (x)})
main :: proc() {_ = (f)((3))}
