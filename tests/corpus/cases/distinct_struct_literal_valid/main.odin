package main
S :: struct{x:int}
D :: distinct S
main :: proc(){v := D{x = 1}; _=v}
