package main
main :: proc(){ v:[3]int; #no_bounds_check { _=v[9] } }
