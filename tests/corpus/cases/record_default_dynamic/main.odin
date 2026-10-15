package main

value :: proc "contextless" () -> int {return 2}
Box :: struct(N: int = value()) {values: [N]int}
main :: proc() {}
