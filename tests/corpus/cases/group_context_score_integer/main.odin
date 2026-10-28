package main
a :: proc(x:[1]int,y:f64) -> int {return 0}
b :: proc(x:[1]bool,y:i64) -> bool {return true}
f :: proc{a,b}
main :: proc(){v: int = f({1}, 1); _ = v}
