package main

identity :: proc(value: $T) -> T where T == int, {return value}
main :: proc() {}
