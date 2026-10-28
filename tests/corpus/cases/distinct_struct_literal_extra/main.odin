package main
S :: struct{x:int}
D :: distinct S
main :: proc(){v := D{1, 2}; _=v}
