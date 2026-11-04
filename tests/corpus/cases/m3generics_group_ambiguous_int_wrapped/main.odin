package main

a :: (proc(x: i32) {})
b :: (proc(x: u32) {})
g :: (proc{a, b})
main :: proc() {(g)((1))}
