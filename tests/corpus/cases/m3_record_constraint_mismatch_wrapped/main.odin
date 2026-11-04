package main

Box :: struct(E: typeid) {x: E}
Other :: struct(E: typeid) {x: E}
f :: (proc(x: ($T/(Box)(($E)))) {_ = (x)})
main :: proc() {a: (Other)((int)); (f)((a))}
