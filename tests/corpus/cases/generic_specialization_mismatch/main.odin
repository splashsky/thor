package main

identity :: proc($T: typeid/int, value: T) -> T {return value}
main :: proc() {_ = identity(string, "text")}
