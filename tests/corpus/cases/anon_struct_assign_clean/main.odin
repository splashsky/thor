package main
take :: proc(s: struct{x: int}) -> struct{x: int} {
return s
}
main :: proc() {
a: struct{x: int} = {x = 1}
b := take(a)
_, _ = a, b
}
