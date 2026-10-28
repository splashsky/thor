package main
S :: struct{x:int}
D :: distinct S
main :: proc(){v:S = D{x = 1}; _=v}
