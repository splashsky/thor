package main
A :: struct{b: B}
B :: struct{a: A, again: A}
main :: proc() {}
