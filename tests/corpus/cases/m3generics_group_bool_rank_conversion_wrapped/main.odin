package main

a :: (proc(x: i32, y: int) -> int {return 1})
b :: (proc(x: b32, y: f32) -> bool {return true})
g :: (proc{a, b})
main :: proc() {_ = (g)((true), (1))}
