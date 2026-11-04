package main

f :: (proc "contextless"(x: ($T)) -> (T) {return (x)})
main :: proc() {_ = (f)(((1) + (2))); _ = (f)(((true) && (false)))}
