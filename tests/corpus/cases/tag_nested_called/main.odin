package main

S :: struct(N: int) {value: struct #align(3) {x: u8}}
main :: proc() {_ = S(2){}}
