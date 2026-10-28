package main
a :: proc(x:[1]int,y:i64) -> int {return 0}
b :: proc(x:[1]bool,y:f64) -> bool {return true}
f :: proc{a,b}
main :: proc(){v: bool = f({true}, 1); _ = v}
