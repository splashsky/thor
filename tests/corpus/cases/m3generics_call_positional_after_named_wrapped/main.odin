package main

f :: (proc "contextless"(x: ($T), y: ($U)) -> (T) {return (x)})
main :: proc() {_ = (f)(y = (true), (1))}
