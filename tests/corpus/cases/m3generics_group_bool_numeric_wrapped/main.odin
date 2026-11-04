package main

a :: (proc "contextless"(x: i32) -> i32 {return (x)})
b :: (proc "contextless"(x: bool) -> bool {return (x)})
g :: (proc{a, b})
main :: proc() {_ = (g)((true)); _ = (g)((1))}
