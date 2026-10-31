package main
g :: proc() -> int { return 1 }
f :: proc(p: bool = ((g()))) {}
main :: proc() {}
