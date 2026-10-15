package main

identity :: proc(value: $T) -> T where value > 0 {return value}
main :: proc() {_ = identity(3)}
