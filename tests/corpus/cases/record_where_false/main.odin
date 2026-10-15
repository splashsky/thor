package main

Box :: struct(N: int) where false {values: [N]int}
main :: proc() {_ = Box(2){}}
