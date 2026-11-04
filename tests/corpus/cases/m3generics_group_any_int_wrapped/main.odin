package main

a :: (proc(#any_int x: i32) -> i32 {return x})
b :: (proc(x: u64) -> u64 {return x})
g :: (proc{a, b})
main :: proc() {x: u32; y: i32 = (g)((x)); _ = y}
