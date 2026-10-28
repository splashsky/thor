package main
A :: [2]int{1,2}
f :: proc() {x: int; _=x; y := [2]int{1,x}; _=y}
main :: proc() {}
