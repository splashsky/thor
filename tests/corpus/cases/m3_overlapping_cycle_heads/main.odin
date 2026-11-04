package main
A :: struct{b:B}
B :: struct{c:C}
C :: struct{a:A,b:B}
main :: proc() {}
