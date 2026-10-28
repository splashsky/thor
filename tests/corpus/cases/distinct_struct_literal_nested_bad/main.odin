package main
S :: struct{x:[1]int}
D :: distinct S
main :: proc(){v := D{x = {true}}; _=v}
