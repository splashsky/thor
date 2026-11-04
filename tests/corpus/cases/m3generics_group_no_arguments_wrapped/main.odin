package main

a :: (proc(x: int) {})
longer :: (proc(y: i32, z: bool) {})
g :: (proc{a, longer})
main :: proc() {(g)()}
