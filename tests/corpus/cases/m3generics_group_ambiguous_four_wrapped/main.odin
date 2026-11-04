package main

a :: (proc(x: i32) {})
b :: (proc(x: u32) {})
c :: (proc(x: i16) {})
d :: (proc(x: u16) {})
g :: (proc{a, b, c, d})
main :: proc() {(g)((1))}
