package main
S :: struct{x:int}
D :: distinct S
main :: proc(){v := D{x = true}; _=v}
