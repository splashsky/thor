package main

a :: (proc(x: []u8, y: i32) {})
b :: (proc(x: []u8, y: u32) {})
g :: (proc{a, b})
f :: proc "contextless" (x: ([]u8), n: (int)) {(g)(((x)[(n):]), (1))}
main :: proc() {}
