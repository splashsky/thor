package main
main :: proc() {
a: struct{x: int} = {x = 1}
b: struct{y: int} = a
_, _ = a, b
}
