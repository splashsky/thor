package main

identity :: proc(value: $T) -> T where false {return value}
main :: proc() {_ = identity(3)}
