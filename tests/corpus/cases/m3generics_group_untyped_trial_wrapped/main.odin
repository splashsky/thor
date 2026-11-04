package main
a :: (proc(x: i32) -> i64 {return i64(x)})
b :: (proc(x: int) -> i32 {return i32(x)})
g :: (proc{a, b})
main :: proc() {y: i32 = (g)((1)); _ = y}
