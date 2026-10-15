package main

Box :: struct(N: int) {values: [N]int}
main :: proc() {n := 2; _ = Box(n){}}
