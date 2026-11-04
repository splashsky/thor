package main

a :: proc(x: i32) {}
b :: proc(x: f32) {}
c :: proc(x: u32) {}
g :: proc{a, b, c}
main :: proc() {g(1)}
