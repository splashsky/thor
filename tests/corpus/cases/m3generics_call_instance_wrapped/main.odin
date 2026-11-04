package main

f :: (proc "contextless"(x: ($T)) -> (T) {return (x)})
main :: proc() {a := (f)((3)); b := (f)((true)); c := (f)((4)); _, _, _ = a, b, c}
