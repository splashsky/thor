package main
S :: struct{x:int}
T :: struct{x:int}
E :: enum {A,B}
F :: enum {A,B}
main :: proc() {
a:map[int]int
b:map[int]int
_ = a & b
}
