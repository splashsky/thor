package main
S :: struct{x:int}
T :: struct{x:int}
E :: enum {A,B}
F :: enum {A,B}
main :: proc() {
a:int
b:S
_ = a & b
}
