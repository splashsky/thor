package main

f :: (proc "contextless"(x: ($T)) -> (T) {b := (x) == (x); return (b)})
main :: proc() {_ = (f)((1)); _ = (f)(("text"))}
