package main

f :: (proc "contextless"(x: ($T)) -> (T) where (T == int) {return (x)})
main :: proc() {_ = (f)((1)); _ = (f)((true))}
