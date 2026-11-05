package main

work :: proc(x: $T, y: Missing) -> T where false { return x }
main :: proc() {}
