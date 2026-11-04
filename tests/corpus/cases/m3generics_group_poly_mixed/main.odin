package main

generic :: proc(x: $T) -> T {return x}
concrete :: proc(x: int) -> bool {return true}
group :: proc{generic, concrete}
main :: proc() {a: int; b: bool; x: bool = group(a); y: bool = group(b); _, _ = x, y}
