package main

a :: (proc() {})
b :: (proc(x: int, y: int) {})
g :: (proc{a, b})
main :: proc() {(g)((1))}
