package main
S :: struct{x:int}
D :: distinct S
main :: proc(){v := D{y = 1}; _=v}
