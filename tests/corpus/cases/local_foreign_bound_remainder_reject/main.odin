package main
main :: proc() { foreign { x: [3 % 0]int }; _ = x }
