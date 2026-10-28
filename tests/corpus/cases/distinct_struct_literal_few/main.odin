package main
S :: struct{x,y:int}
D :: distinct S
main :: proc(){v := D{1}; _=v}
