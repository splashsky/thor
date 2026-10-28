package main
A :: [3]int{1,2,3}
main :: proc(){ #no_bounds_check { _=A[-1] } }
