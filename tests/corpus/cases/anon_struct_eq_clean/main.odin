package main
main :: proc() {
a: struct{x: int} = {x = 1}
b: struct{x: int} = {x = 2}
ok := a == b
_, _, _ = a, b, ok
}
