package main
main :: proc() { foreign { x: [1 / 0]int }; _ = x }
