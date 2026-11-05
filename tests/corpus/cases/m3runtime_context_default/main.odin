package main

work :: proc(allocator := context.allocator) {}
main :: proc() { work() }
