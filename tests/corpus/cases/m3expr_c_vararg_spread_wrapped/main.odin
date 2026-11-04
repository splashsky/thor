package main
f :: proc "c" (#c_vararg items: ..int) {}
main :: proc() {items: []int; f(..(items))}
