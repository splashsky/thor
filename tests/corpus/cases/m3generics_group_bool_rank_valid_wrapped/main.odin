package main

a :: (proc(x: i32, y: int) -> int {return 1})
b :: (proc(x: bool, y: int) -> bool {return true})
g :: (proc{a, b})
main :: proc() {x: bool = (g)((true), (1)); _ = x}
