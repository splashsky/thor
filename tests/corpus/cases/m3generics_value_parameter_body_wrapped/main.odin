package main

f :: (proc($N: ($T)) -> (T) {return (N)})
main :: proc() {x := (f)((3)); _ = x}
