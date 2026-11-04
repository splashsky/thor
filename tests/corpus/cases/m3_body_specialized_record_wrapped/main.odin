package main

Box :: struct(E: typeid) {x: E}
D :: distinct Box(int)
f :: (proc(x: ($T/(Box)(($E)))) {_ = (x)})
main :: proc() {a: D; f(a)}
