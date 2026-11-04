package main

a :: proc(x: i32) {}
b :: proc(x: u32) {}
c :: proc(x: i16) {}
g :: proc{a, b, c}
main :: proc() {g(1)}
