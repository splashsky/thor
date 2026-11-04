package main

concrete :: (proc(xs: ..(int)) -> ([]int) {return (xs)})
generic :: (proc(xs: ..($T)) -> ([]T) {return (xs)})
main :: proc() {a := (concrete)((1), (2)); b := (generic)(..([]int{1, 2})); _, _ = a, b}
