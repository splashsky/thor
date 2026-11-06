package main

E :: (enum {A})
a :: (proc(x: (E), y: (i32)) {})
b :: (proc(x: (E), y: (u32)) {})
g :: (proc{a, b})
f :: proc() {(g)((.A), (i32((1))))}
main :: proc() {}
