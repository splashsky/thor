package main

scale :: proc($N: int, value: int) -> int {return N * value}
main :: proc() {count := 2; _ = scale(count, 3)}
