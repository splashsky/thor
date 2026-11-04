package main

a :: (proc(x: i32) {})
b :: (proc(x: f32) {})
g :: (proc{a, b})
main :: proc() {(g)((true))}
