package main

a :: (proc(x: u8) -> bool {return true})
b :: (proc(x: i32) -> i32 {return x})
g :: (proc{a, b})
main :: proc() {y: i32 = (g)((300)); _ = y}
