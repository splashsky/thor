package main

identity :: proc(value: $T) -> T {return missing_symbol}
main :: proc() {_ = identity(3)}
