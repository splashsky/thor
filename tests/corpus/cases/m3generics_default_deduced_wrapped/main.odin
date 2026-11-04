package main

f :: (proc(x: ($T), y: (T) = (0)) -> (T) {return (x)})
main :: proc() {a := 3; _ = (f)((a))}
