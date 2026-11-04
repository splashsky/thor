package main

f :: (proc(xs: ..($T)) -> ([]T) {return (xs)})
main :: proc() {a: []int; b := (f)(xs = (a)); c := (f)(..(a)); _, _ = b, c}
